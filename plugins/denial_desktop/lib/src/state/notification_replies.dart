import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/state.dart';

import 'reference_shell_controller.dart';

/// What the user types on notifications. The state is the ID of the one
/// whose field is open, null when none is.
final notificationRepliesProvider = NotifierProvider<NotificationReplies, int?>(
  NotificationReplies.new,
);

/// Keeps the words of each notification from the first letter until its app
/// has them. The field itself comes and goes: a banner makes room for the
/// shade, a list row scrolls away, the session locks.
class NotificationReplies extends Notifier<int?> {
  final _drafts = <int, String>{};

  /// How many replies the app of a notification had taken when the words here
  /// were sent ([DesktopNotification.answered]).
  final _sent = <int, int>{};

  @override
  int? build() {
    // A field does not outlive the place it was opened in.
    ref.listen(
      referenceShellProvider.select(
        (state) => (state.quickSettingsEngaged, state.lockLayerVisible),
      ),
      (_, _) => state = null,
    );
    // Deniald can give a number again, and the next one is another app's.
    ref.listen(
      desktopNotificationsProvider.select((state) => state.active),
      (_, active) =>
          _drafts.keys.where((id) => active[id] == null).toList().forEach(_forget),
    );
    return null;
  }

  DesktopNotification? _notification(int id) =>
      ref.read(desktopNotificationsProvider).active[id];

  /// The words that nobody has taken yet.
  String draft(int notificationId) {
    final sent = _sent[notificationId];
    final now = _notification(notificationId);
    if (sent != null && now != null && now.answered > sent) {
      _forget(notificationId);
    }
    return _drafts[notificationId] ?? '';
  }

  void open(int notificationId) {
    state = notificationId;
  }

  /// The words stay, and the field shows them when it opens again.
  void close(int notificationId) {
    if (ref.mounted && state == notificationId) state = null;
  }

  void write(int notificationId, String text) {
    if (_drafts[notificationId] == text) return;
    _sent.remove(notificationId);
    _drafts[notificationId] = text;
  }

  /// Sends what the open field holds, once: the field closes with it. False
  /// when nothing was sent. Then the field stays, with its words.
  bool send(int notificationId) {
    final notification = _notification(notificationId);
    if (state != notificationId ||
        notification == null ||
        !ref
            .read(desktopNotificationsProvider.notifier)
            .reply(notificationId, draft(notificationId))) {
      return false;
    }
    _sent[notificationId] = notification.answered;
    state = null;
    return true;
  }

  void _forget(int notificationId) {
    _drafts.remove(notificationId);
    _sent.remove(notificationId);
  }
}
