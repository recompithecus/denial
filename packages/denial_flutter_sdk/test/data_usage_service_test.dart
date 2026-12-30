import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:test/test.dart';

import 'package:denial_flutter_sdk/src/services/data_usage_service.dart';

/// divergence as the shell sees it: Usage1's properties and two signals.
class _FakeDivergence extends DBusObject {
  _FakeDivergence() : super(DBusObjectPath(divergencePath));

  final Map<String, DBusValue> properties = {
    'Interface': const DBusString('rmnet_data0'),
    'Sim': const DBusString('msisdn:1'),
    'CycleStart': const DBusInt64(1764547200),
    'CycleEnd': const DBusInt64(1767225600),
    'CycleDay': const DBusByte(1),
    'Used': DBusStruct([
      const DBusUint64(3000000000),
      const DBusUint64(200000000),
    ]),
    'Total': const DBusUint64(3200000000),
    'WarningBytes': const DBusUint64(8000000000),
    'LimitBytes': const DBusUint64(10000000000),
    'State': const DBusString('ok'),
  };

  final List<DBusMethodCall> calls = [];
  bool allowed = true;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != divergenceUsageInterface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    calls.add(call);
    return allowed
        ? DBusMethodSuccessResponse()
        : DBusMethodErrorResponse('org.divergence.Error.NotAuthorized');
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      interface == divergenceUsageInterface
      ? DBusGetAllPropertiesResponse(properties)
      : DBusMethodErrorResponse.unknownInterface();

  Future<void> change(Map<String, DBusValue> changed) {
    properties.addAll(changed);
    return emitPropertiesChanged(
      divergenceUsageInterface,
      changedProperties: changed,
    );
  }
}

void main() {
  late DBusServer server;
  late DBusAddress address;
  late DBusClient shell;
  late DataUsageService service;
  final daemons = <DBusClient>[];

  setUp(() async {
    server = DBusServer();
    address = await server.listenAddress(
      DBusAddress.unix(dir: Directory.systemTemp),
    );
    shell = DBusClient(address);
    service = DataUsageService(client: shell);
  });

  tearDown(() async {
    await service.dispose();
    await shell.close();
    for (final daemon in daemons) {
      await daemon.close();
    }
    daemons.clear();
    await server.close();
  });

  Future<_FakeDivergence> startDivergence() async {
    final daemon = DBusClient(address);
    daemons.add(daemon);
    final object = _FakeDivergence();
    await daemon.registerObject(object);
    await daemon.requestName(divergenceName);
    return object;
  }

  Future<DataUsageSnapshot> next(bool Function(DataUsageSnapshot) test) =>
      service.snapshots.firstWhere(test).timeout(const Duration(seconds: 5));

  test('without divergence on the bus it is unavailable and quiet', () async {
    final first = service.snapshots.first;
    await service.start();
    expect((await first).available, isFalse);
    expect(service.current.available, isFalse);
  });

  test('reads the cycle and its limits', () async {
    await startDivergence();
    await service.start();
    final usage = service.current;
    expect(usage.available, isTrue);
    expect(usage.interface, 'rmnet_data0');
    expect(
      (usage.received, usage.sent, usage.total),
      (3000000000, 200000000, 3200000000),
    );
    expect(usage.limitBytes, 10000000000);
    expect(usage.leftBytes, 6800000000);
    expect(usage.usedFraction, closeTo(0.32, 1e-9));
    expect(usage.cycleEnd, DateTime.fromMillisecondsSinceEpoch(1767225600000));
    expect(usage.state, DataUsageState.ok);
  });

  test('follows PropertiesChanged', () async {
    final divergence = await startDivergence();
    await service.start();
    final cut = next((s) => s.state == DataUsageState.cut);
    await divergence.change({
      'State': const DBusString('cut'),
      'Interface': const DBusString(''),
    });
    final usage = await cut;
    expect(usage.interface, isEmpty);
    // Values the signal did not carry stay.
    expect(usage.limitBytes, 10000000000);
  });

  test('comes up when divergence starts after the shell', () async {
    await service.start();
    expect(service.current.available, isFalse);
    final up = next((s) => s.available);
    await startDivergence();
    expect((await up).total, 3200000000);
  });

  test('goes back to unavailable when divergence leaves', () async {
    await startDivergence();
    await service.start();
    final gone = next((s) => !s.available);
    await daemons.removeLast().close();
    expect((await gone).available, isFalse);
  });

  test('passes on the warning and limit signals', () async {
    final divergence = await startDivergence();
    await service.start();
    final events = service.events.take(2).toList();
    await divergence.emitSignal(divergenceUsageInterface, 'WarningReached', [
      const DBusUint64(8000000000),
    ]);
    await divergence.emitSignal(divergenceUsageInterface, 'LimitReached', [
      const DBusUint64(10000000000),
      const DBusBoolean(true),
    ]);
    final [warning, limit] = await events.timeout(const Duration(seconds: 5));
    expect(warning, isA<DataUsageWarningReached>());
    expect(warning.used, 8000000000);
    expect(limit, isA<DataUsageLimitReached>());
    expect((limit as DataUsageLimitReached).cut, isTrue);
  });

  test('raises the limit and lifts it for the cycle', () async {
    final divergence = await startDivergence();
    await service.addToLimit(1000000000);
    await service.overrideCycle();
    final [add, lift] = divergence.calls;
    expect(add.name, 'AddToLimit');
    expect(add.values, [const DBusUint64(1000000000)]);
    expect(lift.name, 'OverrideCycle');
    expect(lift.values, isEmpty);
  });

  test('says when divergence refuses', () async {
    (await startDivergence()).allowed = false;
    await expectLater(
      service.overrideCycle(),
      throwsA(isA<DBusMethodResponseException>()),
    );
  });

  group('formatDataAmount', () {
    test('reads as the tile shows it', () {
      expect(formatDataAmount(6800000000, locale: 'en'), '6.8 GB');
      expect(formatDataAmount(10000000000, locale: 'en'), '10 GB');
      expect(formatDataAmount(2049000000, locale: 'en'), '2 GB');
      expect(formatDataAmount(740400000, locale: 'en'), '740 MB');
      expect(formatDataAmount(12300, locale: 'en'), '12 kB');
      expect(formatDataAmount(0, locale: 'en'), '0 B');
    });
  });

  test('an unknown state reads as ok', () {
    expect(DataUsageState.parse('normal'), DataUsageState.ok);
    expect(DataUsageState.parse('overridden'), DataUsageState.overridden);
  });
}
