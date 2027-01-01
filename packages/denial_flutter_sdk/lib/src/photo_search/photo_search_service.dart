import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import 'photo_search_models.dart';

/// The photo index service, org.denialwm.PhotoSearch1 on the session bus.
/// Calls never throw: a bus error answers as the service missing.
abstract interface class PhotoSearchService {
  Future<PhotoAnswer> search(String text, int limit);
  Future<PhotoAnswer> similar(String path, int limit);
  Future<PhotoIndexState> state();

  /// The index changed; carries nothing.
  Stream<void> get changed;

  /// Cancels this caller's outstanding request.
  Future<void> cancel();
  Future<void> close();
}

/// The service on a D-Bus connection.
class DBusPhotoSearchService implements PhotoSearchService {
  DBusPhotoSearchService(this._client, {bool ownsClient = false})
    : _owns = ownsClient,
      _object = DBusRemoteObject(
        _client,
        name: name,
        path: DBusObjectPath(objectPath),
      );

  static const String name = 'org.denialwm.PhotoSearch1';
  static const String objectPath = '/org/denialwm/PhotoSearch1';
  static const String interface = 'org.denialwm.PhotoSearch1';

  /// A cold model load is allowed about 2 s; past this the answer is late
  /// and the drawer stops waiting.
  static const Duration callTimeout = Duration(seconds: 8);

  final DBusClient _client;
  final bool _owns;
  final DBusRemoteObject _object;

  /// Whether the service is on this bus: running, or able to start on
  /// demand. Other Denial users have no such service; then the drawer
  /// stays exactly as it was.
  static Future<bool> installed(DBusClient client) async {
    try {
      if (await client.nameHasOwner(name)) return true;
      return (await client.listActivatableNames()).contains(name);
    } on Object {
      return false;
    }
  }

  @override
  Future<PhotoAnswer> search(String text, int limit) =>
      _hits('Search', [DBusString(text), DBusUint32(limit)]);

  @override
  Future<PhotoAnswer> similar(String path, int limit) =>
      _hits('Similar', [DBusString(path), DBusUint32(limit)]);

  Future<PhotoAnswer> _hits(String method, List<DBusValue> args) async {
    try {
      final reply = await _object
          .callMethod(
            interface,
            method,
            args,
            replySignature: DBusSignature('sa(sdss)'),
          )
          .timeout(callTimeout);
      return decodeAnswer(reply.values);
    } on Object catch (error) {
      // Never the query: only what failed.
      debugPrint('photo search: $method failed (${error.runtimeType})');
      return const PhotoAnswer(PhotoSearchStatus.unavailable, []);
    }
  }

  @override
  Future<PhotoIndexState> state() async {
    try {
      final reply = await _object
          .callMethod(
            interface,
            'State',
            const [],
            replySignature: DBusSignature('uuub'),
          )
          .timeout(callTimeout);
      final values = reply.values;
      return PhotoIndexState(
        done: values[0].asUint32(),
        total: values[1].asUint32(),
        textPending: values[2].asUint32(),
        charging: values[3].asBoolean(),
      );
    } on Object catch (error) {
      debugPrint('photo search: State failed (${error.runtimeType})');
      return PhotoIndexState.empty;
    }
  }

  @override
  late final Stream<void> changed = DBusRemoteObjectSignalStream(
    object: _object,
    interface: interface,
    name: 'Changed',
  ).map((_) {});

  @override
  Future<void> cancel() async {
    try {
      await _object.callMethod(
        interface,
        'Cancel',
        const [],
        replySignature: DBusSignature(''),
      );
    } on Object {
      // Nothing outstanding, or the service left: either way, done.
    }
  }

  @override
  Future<void> close() async {
    if (_owns) await _client.close();
  }
}

/// A reply's (status, hits) as the shell keeps them. Unknown kinds are
/// skipped; a set that mixes `closest` with clear hits keeps the clear ones
/// (the contract never mixes them).
@visibleForTesting
PhotoAnswer decodeAnswer(List<DBusValue> values) {
  final status = PhotoSearchStatus.parse(values[0].asString());
  final hits = <PhotoHit>[];
  final seen = <String>{};
  for (final value in values[1].asArray()) {
    final fields = value.asStruct();
    final kind = PhotoHitKind.parse(fields[2].asString());
    final path = fields[0].asString();
    if (kind == null || !path.startsWith('/') || !seen.add(path)) continue;
    hits.add(
      PhotoHit(
        path: path,
        score: fields[1].asDouble(),
        kind: kind,
        word: fields[3].asString(),
      ),
    );
  }
  final clear = hits.where((hit) => hit.kind != PhotoHitKind.closest);
  if (clear.isNotEmpty && clear.length != hits.length) {
    return PhotoAnswer(status, clear.toList());
  }
  return PhotoAnswer(status, hits);
}
