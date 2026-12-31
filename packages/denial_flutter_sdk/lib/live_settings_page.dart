/// A plugin's Settings page whose rows follow live state.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'platform.dart' show DenialPluginPagesRead;
import 'plugin_settings.dart';
import 'state.dart' show denialBridgeProvider;

/// A `ShellSettingsPage` whose rows change with the plugin's state: a status,
/// an address, a count. The shell watches what [watchRows] watches through
/// its `ref` and gives Settings the page again when the rows change, so an
/// open page follows within Settings' next read. A page without it is given
/// to Settings when the shell starts and when the language changes, as
/// before.
abstract interface class ShellLiveSettingsPage {
  /// The page's rows now. The shell uses these instead of
  /// `ShellSettingsPage.rows`.
  List<SettingsEntry> watchRows(BuildContext context, WidgetRef ref);
}

/// A `ShellSettingsPage` whose rows have something to press
/// ([SettingsButtons], [SettingsAction], [SettingsSwitch] and
/// [SettingsChoice]).
abstract interface class ShellSettingsPageActions {
  /// Does what the user pressed and says what came of it. Settings waits up
  /// to a minute.
  ///
  /// Settings repeats a press after an uncertain answer, with the same
  /// [SettingsPress.requestId]. The shell joins a repeat to a press that still
  /// runs. After that it is for the page to recognise the id, so that one
  /// confirmation never spends twice. The rows may have changed since
  /// Settings read them: check that the press still makes sense.
  Future<SettingsPressAnswer> act(WidgetRef ref, SettingsPress press);
}

@immutable
final class SettingsPress {
  const SettingsPress({
    required this.row,
    required this.action,
    required this.requestId,
  });

  /// The row's [SettingsLiveRow.id].
  final String row;

  /// The button's [SettingsButton.id], [SettingsSwitch.turnOn] or
  /// [SettingsSwitch.turnOff], or the picked key of
  /// [SettingsChoice.choices].
  final String action;

  /// A lowercase UUID v4 that Settings makes once for each press, and once
  /// for each confirmation it shows.
  final String requestId;
}

enum SettingsPressOutcome {
  done,

  /// Nothing changed.
  refused,

  /// Nobody can say what happened. Settings lets the user try again with the
  /// same [SettingsPress.requestId].
  uncertain,
}

@immutable
final class SettingsPressAnswer {
  const SettingsPressAnswer.done([this.message = ''])
    : outcome = SettingsPressOutcome.done;
  const SettingsPressAnswer.refused(this.message)
    : outcome = SettingsPressOutcome.refused;
  const SettingsPressAnswer.uncertain(this.message)
    : outcome = SettingsPressOutcome.uncertain;

  final SettingsPressOutcome outcome;

  /// One short sentence for the user.
  final String message;
}

/// Whether Settings shows a plugin's page now, on this shell. A page that
/// fetches its state does so while this is true, and rests otherwise.
final settingsPagesShownProvider = NotifierProvider<SettingsPagesShown, bool>(
  SettingsPagesShown.new,
);

final class SettingsPagesShown extends Notifier<bool> {
  /// Settings reads the pages every two seconds, and the shell hears of it
  /// every five. Two missed in a row mean that the page is closed.
  static const _forgetAfter = Duration(seconds: 12);

  Timer? _forget;

  @override
  bool build() {
    final reads = ref.watch(denialBridgeProvider).pluginPageEvents.listen((
      event,
    ) {
      if (event is! DenialPluginPagesRead) return;
      _forget?.cancel();
      _forget = Timer(_forgetAfter, () => state = false);
      state = true;
    });
    ref.onDispose(() {
      _forget?.cancel();
      unawaited(reads.cancel());
    });
    return false;
  }
}
