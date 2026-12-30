import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// netgate, Phonewave's per-app mobile data block, on the system bus. Its
/// name may still change; the path and the interface follow it.
const netgateName = 'org.netgate';
final netgatePath = '/${netgateName.replaceAll('.', '/')}';
const netgatePolicyInterface = '$netgateName.Policy1';

final dataSaverServiceProvider = Provider<DataSaverService>((ref) {
  final service = DataSaverService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// Whether Data Saver is on; null on a device without netgate.
final dataSaverProvider = StreamProvider<bool?>((ref) {
  final service = ref.watch(dataSaverServiceProvider);
  unawaited(service.start());
  return service.states;
});

/// Reads and sets netgate's Data Saver: while it is on, apps that are not on
/// screen get no mobile data unless the user let them. netgate is a system
/// service and is never started from here.
class DataSaverService {
  DataSaverService({DBusClient? client})
    : _client = client ?? DBusClient.system(),
      _ownsClient = client == null;

  final DBusClient _client;
  final bool _ownsClient;
  final _states = StreamController<bool?>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _started = false;
  bool _disposed = false;
  bool _published = false;
  int _reads = 0;
  bool? current;
  static const _timeout = Duration(seconds: 5);

  Stream<bool?> get states => _states.stream;

  DBusRemoteObject get _object => DBusRemoteObject(
    _client,
    name: netgateName,
    path: DBusObjectPath(netgatePath),
  );

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    _subscriptions
      ..add(
        _object.propertiesChanged.listen((signal) {
          if (signal.propertiesInterface == netgatePolicyInterface &&
              (signal.changedProperties.containsKey('DataSaver') ||
                  signal.invalidatedProperties.contains('DataSaver'))) {
            unawaited(_read());
          }
        }, onError: (_) => unawaited(_read())),
      )
      ..add(
        _client.nameOwnerChanged
            .where((event) => event.name == netgateName)
            .listen((_) => unawaited(_read())),
      );
    await _read();
  }

  /// Turns Data Saver on or off. Throws when netgate refuses: it asks polkit,
  /// and the active user may.
  Future<void> setEnabled(bool enabled) => _object
      .callMethod(netgatePolicyInterface, 'SetDataSaver', [
        DBusBoolean(enabled),
      ], replySignature: DBusSignature(''))
      .timeout(_timeout);

  /// Only the latest read counts: an earlier one may answer after it.
  Future<void> _read() async {
    final read = ++_reads;
    bool? state;
    try {
      if (await _client.nameHasOwner(netgateName).timeout(_timeout)) {
        final value = await _object
            .getProperty(
              netgatePolicyInterface,
              'DataSaver',
              signature: DBusSignature('b'),
            )
            .timeout(_timeout);
        state = value.asBoolean();
      }
    } on Object {
      // Not allowed on the bus, gone between the two calls, or stuck.
      state = null;
    }
    if (_disposed || read != _reads || (_published && state == current)) {
      return;
    }
    _published = true;
    current = state;
    _states.add(state);
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    if (_ownsClient) await _client.close();
    await _states.close();
  }
}
