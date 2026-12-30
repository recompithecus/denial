import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data_usage_snapshot.dart';

export 'data_usage_snapshot.dart';

/// divergence, Phonewave's mobile data counter, on the system bus.
const divergenceName = 'org.divergence';
const divergencePath = '/org/divergence';
const divergenceUsageInterface = '$divergenceName.Usage1';

final dataUsageServiceProvider = Provider<DataUsageService>((ref) {
  final service = DataUsageService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// The current SIM's cycle; [DataUsageSnapshot.available] is false on a
/// device without divergence.
final dataUsageProvider = StreamProvider<DataUsageSnapshot>((ref) {
  final service = ref.watch(dataUsageServiceProvider);
  unawaited(service.start());
  return service.snapshots;
});

/// Reads `org.divergence.Usage1` and follows it: PropertiesChanged updates
/// the snapshot in place, the warning and limit signals go out as
/// [events], and the bus name coming or going reads it again. Without
/// divergence on the bus the snapshot is [DataUsageSnapshot.available]
/// false and nothing is started: divergence is a system service, never
/// activated from here. After a cut-off [addToLimit] and [overrideCycle]
/// turn data on again; the warning and the limit themselves are set
/// elsewhere.
class DataUsageService {
  DataUsageService({DBusClient? client})
    : _client = client ?? DBusClient.system(),
      _ownsClient = client == null;

  final DBusClient _client;
  final bool _ownsClient;
  final _snapshots = StreamController<DataUsageSnapshot>.broadcast();
  final _events = StreamController<DataUsageEvent>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _started = false;
  bool _disposed = false;
  bool _published = false;
  bool _again = false;
  Future<void>? _reading;
  DataUsageSnapshot current = const DataUsageSnapshot();
  static const _timeout = Duration(seconds: 5);

  Stream<DataUsageSnapshot> get snapshots => _snapshots.stream;

  /// WarningReached and LimitReached, as they come.
  Stream<DataUsageEvent> get events => _events.stream;

  DBusRemoteObject get _object => DBusRemoteObject(
    _client,
    name: divergenceName,
    path: DBusObjectPath(divergencePath),
  );

  DBusSignalStream _signals({required String interface, String? name}) =>
      DBusSignalStream(
        _client,
        sender: divergenceName,
        interface: interface,
        name: name,
        path: DBusObjectPath(divergencePath),
      );

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    _subscriptions
      ..add(
        _signals(
          interface: 'org.freedesktop.DBus.Properties',
          name: 'PropertiesChanged',
        ).listen(_propertiesChanged, onError: (_) => unawaited(refresh())),
      )
      ..add(_signals(interface: divergenceUsageInterface).listen(_signal))
      ..add(
        _client.nameOwnerChanged
            .where((event) => event.name == divergenceName)
            .listen((_) => unawaited(refresh())),
      );
    await refresh();
  }

  void _propertiesChanged(DBusSignal signal) {
    if (signal.values case [
      DBusString(value: divergenceUsageInterface),
      final DBusDict changed,
      final DBusArray invalidated,
    ]) {
      // Values that arrive before the first read wait for it.
      if (!current.available || invalidated.children.isNotEmpty) {
        unawaited(refresh());
        return;
      }
      _publish(
        DataUsageSnapshot.fromProperties(
          changed.asStringVariantDict(),
          previous: current,
        ),
      );
    }
  }

  void _signal(DBusSignal signal) {
    final event = switch ((signal.name, signal.values)) {
      ('WarningReached', [DBusUint64(:final value)]) => DataUsageWarningReached(
        value,
      ),
      (
        'LimitReached',
        [DBusUint64(:final value), DBusBoolean(value: final cut)],
      ) =>
        DataUsageLimitReached(value, cut: cut),
      _ => null,
    };
    if (event != null && !_disposed) _events.add(event);
  }

  /// Raises the limit [bytes] above what is used, or above the old limit when
  /// that is higher. divergence then turns data it had cut on again and cuts
  /// it at the new limit. Throws when divergence refuses.
  Future<void> addToLimit(int bytes) =>
      _call('AddToLimit', [DBusUint64(bytes)]);

  /// No limit until the cycle ends: divergence turns data it had cut on
  /// again and keeps the limit for the next cycle. Throws when divergence
  /// refuses.
  Future<void> overrideCycle() => _call('OverrideCycle');

  /// divergence asks polkit whether the caller may (the active user may).
  Future<void> _call(String method, [List<DBusValue> values = const []]) =>
      _object
          .callMethod(
            divergenceUsageInterface,
            method,
            values,
            replySignature: DBusSignature(''),
          )
          .timeout(_timeout);

  /// Reads every property again; one read at a time, a request during a
  /// read runs once after it.
  Future<void> refresh() {
    if (_disposed) return Future.value();
    if (_reading != null) {
      _again = true;
      return _reading!;
    }
    return _reading = _read().whenComplete(() {
      _reading = null;
      if (_again) {
        _again = false;
        unawaited(refresh());
      }
    });
  }

  Future<void> _read() async {
    DataUsageSnapshot snapshot;
    try {
      if (!await _client.nameHasOwner(divergenceName).timeout(_timeout)) {
        snapshot = const DataUsageSnapshot();
      } else {
        final properties = await _object
            .getAllProperties(divergenceUsageInterface)
            .timeout(_timeout);
        snapshot = DataUsageSnapshot.fromProperties(properties);
      }
    } on Object {
      // Not allowed on the bus, gone between the two calls, or stuck: the
      // tile shows what it shows without divergence.
      snapshot = const DataUsageSnapshot();
    }
    _publish(snapshot);
  }

  void _publish(DataUsageSnapshot snapshot) {
    if (_disposed || (_published && snapshot == current)) return;
    _published = true;
    current = snapshot;
    _snapshots.add(snapshot);
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    if (_ownsClient) await _client.close();
    await _snapshots.close();
    await _events.close();
  }
}
