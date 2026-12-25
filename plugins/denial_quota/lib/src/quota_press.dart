/// What a press on the page does, and what the user hears of it.
library;

import 'package:denial_flutter_sdk/live_settings_page.dart';

import 'quota_controller.dart';
import 'quota_reading.dart';
import 'quota_refill.dart';
import 'quota_router.dart';
import 'quota_rows.dart';
import 'quota_words.dart';

final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

const _gone = SettingsPressAnswer.refused('That account is gone.');
const _offline = SettingsPressAnswer.refused("Can't reach quota.");

Future<SettingsPressAnswer> pressQuota(
  QuotaController quota,
  SettingsPress press, {
  QuotaWords words = const QuotaWords(),
}) async {
  final row = parseRowId(press.row);
  if (row == null) return _gone;
  if (press.action == QuotaButton.refill) {
    return _refill(quota, row, press.requestId, words);
  }
  final state = quota.current;
  final group = state.reading?.group(row.group);
  if (group?.account(row.email) == null) return _gone;
  if (!state.live) return _offline;
  final mode = press.action == QuotaButton.pin
      ? PinMode.untilDrained
      : PinMode.of(press.action);
  if (mode != null) {
    return _pinAnswer(await quota.pin(row.group, row.email, mode));
  }
  return press.action == QuotaButton.unpin
      ? _pinAnswer(await quota.unpin(row.group))
      : _gone;
}

SettingsPressAnswer _pinAnswer(PinOutcome outcome) => switch (outcome) {
  PinHeld() || PinGone() => const SettingsPressAnswer.done(),
  PinRefused(message: '', :final result) => SettingsPressAnswer.refused(
    result == 'unavailable'
        ? "That account can't be pinned now."
        : 'The router refused.',
  ),
  PinRefused(:final message) => SettingsPressAnswer.refused(message),
  PinUncertain() => const SettingsPressAnswer.uncertain(
    'No clear answer. This page shows what happened soon.',
  ),
};

Future<SettingsPressAnswer> _refill(
  QuotaController quota,
  QuotaRowId row,
  String requestId,
  QuotaWords words,
) async {
  if (!_uuidV4.hasMatch(requestId)) {
    return const SettingsPressAnswer.refused('Open the refill again.');
  }
  final state = quota.current;
  final group = state.reading?.group(row.group);
  final account = group?.account(row.email);
  final service = group?.name ?? row.group;
  // A retry asks what became of the first press. It must go out, whatever
  // the reading says now: that refill may be spent already.
  if (!quota.sentRefill(requestId)) {
    if (group == null || account == null) return _gone;
    if (!state.live) return _offline;
    final preview = refillPreview(account, state.now);
    if (preview == null) {
      return const SettingsPressAnswer.refused('There is nothing to refill.');
    }
    if (preview.hold case final hold?) {
      return SettingsPressAnswer.refused(
        holdWords(service, hold, words, state.now),
      );
    }
  }
  final outcome = await quota.refill(
    group: row.group,
    email: row.email,
    restarts: account?.refills?.restartsWindows ?? row.group == 'codex',
    requestId: requestId,
  );
  return switch (outcome) {
    RefillSpent(already: false) => const SettingsPressAnswer.done(),
    RefillSpent() => const SettingsPressAnswer.done(
      'This refill was already used.',
    ),
    RefillRefused(result: 'not_limited') => SettingsPressAnswer.refused(
      refillTooEarly(service),
    ),
    RefillRefused(message: '') => const SettingsPressAnswer.refused(
      'The router refused.',
    ),
    RefillRefused(:final message) => SettingsPressAnswer.refused(message),
    RefillUncertain() => const SettingsPressAnswer.uncertain(
      'No clear answer. Try again uses the same request.',
    ),
  };
}
