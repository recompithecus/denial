import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:test/test.dart';

import 'package:denial_flutter_sdk/src/services/data_saver_service.dart';

class _FakeNetgate extends DBusObject {
  _FakeNetgate() : super(DBusObjectPath(netgatePath));

  bool on = false;
  bool allowed = true;

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async =>
      interface == netgatePolicyInterface && name == 'DataSaver'
      ? DBusGetPropertyResponse(DBusBoolean(on))
      : DBusMethodErrorResponse.unknownProperty();

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != netgatePolicyInterface ||
        call.name != 'SetDataSaver') {
      return DBusMethodErrorResponse.unknownMethod();
    }
    if (!allowed) {
      return DBusMethodErrorResponse('org.freedesktop.DBus.Error.AccessDenied');
    }
    on = call.values.single.asBoolean();
    await emitPropertiesChanged(
      netgatePolicyInterface,
      changedProperties: {'DataSaver': DBusBoolean(on)},
    );
    return DBusMethodSuccessResponse();
  }
}

void main() {
  late DBusServer server;
  late DBusAddress address;
  late DBusClient shell;
  late DBusClient daemon;
  late DataSaverService service;

  setUp(() async {
    server = DBusServer();
    address = await server.listenAddress(
      DBusAddress.unix(dir: Directory.systemTemp),
    );
    shell = DBusClient(address);
    daemon = DBusClient(address);
    service = DataSaverService(client: shell);
  });

  tearDown(() async {
    await service.dispose();
    await shell.close();
    await daemon.close();
    await server.close();
  });

  Future<_FakeNetgate> startNetgate() async {
    final object = _FakeNetgate();
    await daemon.registerObject(object);
    await daemon.requestName(netgateName);
    return object;
  }

  Future<bool?> next(bool? state) => service.states
      .firstWhere((value) => value == state)
      .timeout(const Duration(seconds: 5));

  test('the path and the interface follow the name', () {
    expect(netgatePath, '/org/netgate');
    expect(netgatePolicyInterface, 'org.netgate.Policy1');
  });

  test('without netgate there is no state', () async {
    final first = service.states.first;
    await service.start();
    expect(await first, isNull);
  });

  test('turns on and off, and follows netgate', () async {
    final netgate = await startNetgate();
    await service.start();
    expect(service.current, isFalse);
    final on = next(true);
    await service.setEnabled(true);
    await on;
    expect(netgate.on, isTrue);
    final off = next(false);
    await service.setEnabled(false);
    await off;
    expect(netgate.on, isFalse);
  });

  test('comes with netgate and goes with it', () async {
    await service.start();
    final up = next(false);
    await startNetgate();
    await up;
    final gone = next(null);
    await daemon.close();
    await gone;
    expect(service.current, isNull);
  });

  test('says when netgate refuses', () async {
    (await startNetgate()).allowed = false;
    await service.start();
    await expectLater(
      service.setEnabled(true),
      throwsA(isA<DBusMethodResponseException>()),
    );
    expect(service.current, isFalse);
  });
}
