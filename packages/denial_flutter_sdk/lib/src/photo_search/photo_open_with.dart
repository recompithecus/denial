import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

/// How "Open with…" ended.
enum OpenWithOutcome {
  /// The chosen app was started with the file.
  opened,

  /// The user cancelled the chooser.
  cancelled,

  /// The portal ended the request without asking (the file went away, or
  /// nothing opens it).
  ended,

  /// The file is gone or unreadable: the portal was never asked.
  missing,

  /// The portal is not there.
  failed,
}

/// Hands a file to the app the user picks: org.freedesktop.portal.OpenURI
/// OpenFile with the file's descriptor and ask=true, so the desktop's own
/// chooser (Denial's, with Just once and Always) asks every time.
///
/// The descriptor is opened read-only and without `writable`: an app that
/// is not sandboxed receives the file's own path either way, so Markup
/// saves beside the original; a sandboxed one gets a read-only copy.
class PortalOpenWith {
  PortalOpenWith(this._client, {@visibleForTesting this.openFile = _openRead});

  final DBusClient _client;

  /// Opens the photo's descriptor; a test sees what was opened.
  final Future<RandomAccessFile> Function(String path) openFile;

  static Future<RandomAccessFile> _openRead(String path) => File(path).open();

  static const String _portal = 'org.freedesktop.portal.Desktop';
  static const String _path = '/org/freedesktop/portal/desktop';

  /// The chooser waits for the user; past this the request is let go.
  static const Duration answerTimeout = Duration(minutes: 10);

  Future<OpenWithOutcome> open(String path) async {
    final RandomAccessFile file;
    try {
      file = await openFile(path);
    } on Object {
      return OpenWithOutcome.missing;
    }
    final token = 'denial_photo_${Random().nextInt(1 << 31)}';
    final answer = Completer<OpenWithOutcome>();
    String? handle;
    final early = <DBusSignal>[];
    void settle(DBusSignal signal) {
      if (answer.isCompleted) return;
      final code = signal.values.isEmpty ? 2 : signal.values[0].asUint32();
      answer.complete(switch (code) {
        0 => OpenWithOutcome.opened,
        1 => OpenWithOutcome.cancelled,
        _ => OpenWithOutcome.ended,
      });
    }

    // Listen before asking: the answer may come before the reply.
    final responses =
        DBusSignalStream(
          _client,
          sender: _portal,
          interface: 'org.freedesktop.portal.Request',
          name: 'Response',
        ).listen((signal) {
          if (handle == null) {
            early.add(signal);
          } else if (signal.path.value == handle) {
            settle(signal);
          }
        });
    try {
      final reply = await DBusRemoteObject(
        _client,
        name: _portal,
        path: DBusObjectPath(_path),
      ).callMethod(
        'org.freedesktop.portal.OpenURI',
        'OpenFile',
        [
          const DBusString(''),
          DBusUnixFd(ResourceHandle.fromFile(file)),
          DBusDict.stringVariant({
            'ask': const DBusBoolean(true),
            'handle_token': DBusString(token),
          }),
        ],
        replySignature: DBusSignature('o'),
      );
      handle = reply.values[0].asObjectPath().value;
      for (final signal in early) {
        if (signal.path.value == handle) settle(signal);
      }
    } on Object catch (error) {
      debugPrint('open with: OpenFile failed (${error.runtimeType})');
      await responses.cancel();
      return OpenWithOutcome.failed;
    } finally {
      // The portal holds its own copy once the call is in; never leak ours.
      await file.close();
    }
    try {
      return await answer.future.timeout(
        answerTimeout,
        onTimeout: () => OpenWithOutcome.ended,
      );
    } finally {
      await responses.cancel();
    }
  }
}
