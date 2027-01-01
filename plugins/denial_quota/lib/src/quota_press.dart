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

const _gone = SettingsPressAnswer.refused(_accountGone);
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
    return _pinAnswer(group!, await quota.pin(row.group, row.email, mode));
  }
  return press.action == QuotaButton.unpin
      ? _pinAnswer(group!, await quota.unpin(row.group))
      : _gone;
}

SettingsPressAnswer _pinAnswer(QuotaGroup group, PinOutcome outcome) =>
    switch (outcome) {
      PinHeld() || PinGone() => const SettingsPressAnswer.done(),
      PinRefused(:final why) => SettingsPressAnswer.refused(
        pinRefusalWords(group.name, why),
      ),
      PinUncertain() => const SettingsPressAnswer.uncertain(
        'No clear answer. This page will show what happened.',
      ),
    };

const _unread = "The router can't read this request.";
const _notAllowed = "The router doesn't allow this phone.";
const _accountGone = 'That account is gone.';
const _signedInTwice = 'That account is signed in twice.';
const _noAddress = 'Check the router URL.';

String pinRefusalWords(String service, PinRefusal why) => switch (why) {
  PinRefusal.invalidRequest || PinRefusal.confirmationRequired => _unread,
  PinRefusal.originRejected => _notAllowed,
  PinRefusal.accountNotFound => _accountGone,
  PinRefusal.ambiguousAccount => _signedInTwice,
  PinRefusal.unavailable => 'That account has no quota right now.',
  PinRefusal.unsupportedProvider => "$service accounts can't be pinned.",
  PinRefusal.noAddress => _noAddress,
};

String refillRefusalWords(String service, RefillRefusal why) => switch (why) {
  RefillRefusal.invalidRequest || RefillRefusal.confirmationRequired => _unread,
  RefillRefusal.originRejected => _notAllowed,
  RefillRefusal.accountNotFound => _accountGone,
  RefillRefusal.ambiguousAccount => _signedInTwice,
  RefillRefusal.unavailable => "There's no refill to use right now.",
  RefillRefusal.notLimited => refillTooEarly(service),
  RefillRefusal.cooldown =>
    "$service won't take a refill yet.\nTry again later.",
  RefillRefusal.ineligible => "That account can't use refills.",
  RefillRefusal.requestConflict => 'Open the refill again.',
  RefillRefusal.earlierPending =>
    "An earlier refill hasn't had a clear answer yet.",
  RefillRefusal.loginRejected => '$service needs you to sign in again.',
  RefillRefusal.noAddress => _noAddress,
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
    RefillSpent(already: false) => const SettingsPressAnswer.done('Refilled'),
    RefillSpent() => const SettingsPressAnswer.done(
      'This refill was already used.',
    ),
    RefillRefused(:final why) => SettingsPressAnswer.refused(
      refillRefusalWords(service, why),
    ),
    RefillUncertain() => const SettingsPressAnswer.uncertain(
      "No clear answer. Trying again won't use a second refill.",
    ),
  };
}
