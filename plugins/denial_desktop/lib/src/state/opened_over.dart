/// A window the shell opens over the app in front, such as the screenshot
/// editor the preview card starts. The phone treats it as that app's own
/// dialog (see `left_app.dart`): the app is not minimized behind it, and it
/// is in front again when the window closes, as after any app closes.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/state.dart';

/// The app a window opens over, and which window that is.
@immutable
class OpenedOver {
  const OpenedOver({required this.app, required this.before, this.window});

  /// The window in front when the shell opened it.
  final int app;

  /// The windows open before it: the first new one is it.
  final Set<int> before;

  /// Its window, once it has appeared.
  final int? window;

  /// [app] for its window, and for any new window until that is known;
  /// null for every other window.
  int? parentOf(int id) => switch (window) {
    null => before.contains(id) ? null : app,
    final window => id == window ? app : null,
  };

  /// Its window among the [open] user apps, once one is new.
  OpenedOver seen(Iterable<int> open) {
    if (window != null) return this;
    for (final id in open) {
      if (!before.contains(id)) {
        return OpenedOver(app: app, before: before, window: id);
      }
    }
    return this;
  }

  /// Whether its window has closed: it was seen and is not [open] now.
  bool closedIn(Set<int> open) => window != null && !open.contains(window);

  /// The app to bring to front once its window has closed: [app] while it
  /// is open, not minimized, and nothing else came to [front].
  int? returnTo({
    required Set<int> open,
    required Set<int> minimized,
    required int? front,
  }) =>
      closedIn(open) &&
          open.contains(app) &&
          !minimized.contains(app) &&
          (front == null || front == app)
      ? app
      : null;
}

final openedOverProvider = NotifierProvider<OpenedOverController, OpenedOver?>(
  OpenedOverController.new,
);

class OpenedOverController extends Notifier<OpenedOver?> {
  @override
  OpenedOver? build() {
    ref.listen(shellControllerProvider, (_, shell) => _follow(shell));
    return null;
  }

  /// A window is about to open over the app in front; nothing when no app
  /// is in front.
  void openOverFront() {
    final shell = ref.read(shellControllerProvider);
    final front = shell.foregroundObjectId;
    state = front == null
        ? null
        : OpenedOver(
            app: front,
            before: {for (final window in shell.windows) window.objectId},
          );
  }

  /// The window opened over it is done with, as when its process ended.
  void clear() => state = null;

  void _follow(ShellState shell) {
    final current = state;
    if (current == null) return;
    final apps = [
      for (final window in shell.windows)
        if (window.isUserApp) window,
    ];
    final open = {for (final window in apps) window.objectId};
    final next = current.seen(open);
    final back = next.returnTo(
      open: open,
      minimized: {
        for (final window in apps)
          if (window.minimized) window.objectId,
      },
      front: shell.foregroundObjectId,
    );
    if (next.closedIn(open)) {
      state = null;
    } else if (!identical(next, current)) {
      state = next;
    }
    if (back == null) return;
    final app = apps.firstWhere((window) => window.objectId == back);
    // Deferred: the shell's own state is being updated as this runs.
    Future.microtask(() {
      if (ref.mounted) {
        ref.read(shellControllerProvider.notifier).focusWindow(app);
      }
    });
  }
}
