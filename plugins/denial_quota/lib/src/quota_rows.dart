/// The page's rows from what is known. Pure: the state has the clock.
library;

import 'package:denial_flutter_sdk/plugin_settings.dart';

import 'quota_controller.dart';
import 'quota_marks.dart';
import 'quota_pace.dart';
import 'quota_reading.dart';
import 'quota_refill.dart';
import 'quota_words.dart';

/// The buttons, by the id a press comes back with.
abstract final class QuotaButton {
  static const pin = 'pin';
  static const unpin = 'unpin';
  static const refill = 'refill';

  /// [PinMode.wire] of each choice.
  static final untilDrained = PinMode.untilDrained.wire;
  static final hours12 = PinMode.hours12.wire;
}

/// A row with buttons, named by its account: `codex/a@example.com/pin`.
typedef QuotaRowId = ({String group, String email, String row});

const _pinRow = 'pin';
const _refillRow = 'refill';

String _rowId(QuotaGroup group, QuotaAccount account, [String? row]) =>
    [group.id, account.email, ?row].join('/');

QuotaRowId? parseRowId(String id) {
  final first = id.indexOf('/'), last = id.lastIndexOf('/');
  if (first <= 0 || last <= first + 1 || last == id.length - 1) return null;
  return (
    group: id.substring(0, first),
    email: id.substring(first + 1, last),
    row: id.substring(last + 1),
  );
}

const _marks = {'claude': claudeMark, 'codex': codexMark};

List<SettingsEntry> quotaRows(QuotaState state, QuotaWords words) {
  final reading = state.reading;
  return [
    ?_notice(state),
    if (reading != null)
      for (final group in reading.pinnable) ...[
        SettingsHeading(
          group.id,
          label: group.name,
          trailing: switch (group.inUse) {
            null => 'Auto',
            final account => 'Now on ${accountName(group, account)}',
          },
          icon: _marks[group.id],
        ),
        for (final account in shownAccounts(group))
          ..._card(state, words, group, account),
      ],
  ];
}

SettingsNotice? _notice(QuotaState state) {
  String? old(DateTime? at) =>
      at == null ? null : age(state.now.difference(at));
  final text = switch (state.link) {
    QuotaLink.starting => 'Reading quota…',
    QuotaLink.noAddress => 'Set the router address',
    QuotaLink.badAddress => 'Check the router URL',
    QuotaLink.offline => [
      'Offline',
      if (old(state.readAt) case final old?) 'last read $old',
    ].join(', '),
    QuotaLink.online when state.stalled =>
      'Last read ${old(state.read?.updatedAt)}',
    QuotaLink.online => null,
  };
  return text == null ? null : SettingsNotice('notice', text: text);
}

/// The accounts with something to show. One the router cannot read has no
/// windows, and stays only while it is pinned, so that it can be unpinned.
Iterable<QuotaAccount> shownAccounts(QuotaGroup group) => group.accounts.where(
  (account) =>
      account.windows.isNotEmpty ||
      (group.pin != null && account.isAt(group.pin!.email)),
);

/// The part before the @, unless another account of the group has the same.
String accountName(QuotaGroup group, QuotaAccount account) {
  String short(QuotaAccount account) => account.email.split('@').first;
  final same = group.accounts.where((other) => short(other) == short(account));
  return same.length > 1 ? account.email : short(account);
}

List<SettingsEntry> _card(
  QuotaState state,
  QuotaWords words,
  QuotaGroup group,
  QuotaAccount account,
) {
  final now = state.now;
  final pin = switch (group.pin) {
    final pin? when pin.inForce(now) && account.isAt(pin.email) => pin,
    _ => null,
  };
  final preview = refillPreview(account, now);
  return [
    SettingsMeters(
      _rowId(group, account),
      label: accountName(group, account),
      description: pin == null ? '' : _pinNote(pin, words),
      bars: _bars(orderedWindows(account.windows), now),
    ),
    SettingsButtons(
      _rowId(group, account, _pinRow),
      buttons: pin == null
          ? [
              SettingsButton(
                QuotaButton.pin,
                label: 'Pin',
                enabled: state.live && account.available,
              ),
            ]
          : [
              for (final (mode, label) in const [
                (PinMode.untilDrained, 'Until drained'),
                (PinMode.hours12, '12 hours'),
              ])
                SettingsButton(
                  mode.wire,
                  label: label,
                  selected: pin.mode == mode,
                  enabled: state.live,
                ),
              SettingsButton(
                QuotaButton.unpin,
                label: 'Unpin',
                enabled: state.live,
              ),
            ],
    ),
    if (preview != null) _refill(state, words, group, account, preview),
  ];
}

String _pinNote(QuotaPin pin, QuotaWords words) => switch (pin) {
  RestingPin(:final backAt?) => 'Back at ${words.time(backAt)}',
  RestingPin() => 'Resting',
  ActivePin(mode: PinMode.hours12, :final expiresAt?) =>
    'Until ${words.time(expiresAt)}',
  ActivePin() => '',
};

/// The points that [before] lacks go on the bars after a refill.
List<SettingsBar> _bars(
  List<QuotaWindow> windows,
  DateTime now, {
  List<QuotaWindow>? before,
}) => [
  for (final (index, window) in windows.indexed)
    SettingsBar(
      label: windowLabel(window),
      remaining: window.remaining,
      value: '${window.remaining.round()}',
      reset: switch (window.resetsAt) {
        null => '',
        final at => countdown(at.difference(now)),
      },
      tone: switch (standing(window, now)) {
        Standing.even => SettingsTone.none,
        Standing.over => SettingsTone.warning,
        Standing.short => SettingsTone.bad,
      },
      pace: evenSpend(window, now),
      added: before == null
          ? null
          : window.remaining - before[index].remaining,
    ),
];

SettingsAction _refill(
  QuotaState state,
  QuotaWords words,
  QuotaGroup group,
  QuotaAccount account,
  RefillPreview preview,
) {
  final now = state.now;
  return SettingsAction(
    _rowId(group, account, _refillRow),
    label: preview.count == 1 ? '1 refill' : '${preview.count} refills',
    note: 'by ${words.day(preview.expiresAt, now)}',
    noteTone: expiresSoon(preview.expiresAt, now)
        ? SettingsTone.warning
        : SettingsTone.none,
    icon: refillMark,
    button: SettingsButton(
      QuotaButton.refill,
      label: 'Refill',
      enabled: state.live,
    ),
    confirmation: SettingsConfirmation(
      title: 'Refill ${group.name}, ${accountName(group, account)}?',
      line: _dateLine(preview, words, now),
      before: _bars(preview.before, now),
      after: _bars(preview.after, now, before: preview.before),
      confirmLabel: 'Refill',
      held: switch (preview.hold) {
        null => null,
        final hold => holdWords(group.name, hold, words, now),
      },
    ),
  );
}

/// What becomes of the date of the longest window.
String _dateLine(RefillPreview preview, QuotaWords words, DateTime now) {
  final before = preview.before[preview.longest].resetsAt;
  final after = preview.after[preview.longest].resetsAt;
  if (after == null) return '';
  if (!preview.restarts) {
    return 'Still resets ${words.moment(after, now)}. '
        'You have ${span(after.difference(now))} to use it.';
  }
  if (before == null) return 'Next reset is ${words.moment(after, now)}.';
  // A week from now has today's name.
  final from = words.weekday(before) == words.weekday(after)
      ? words.date(before)
      : words.weekday(before);
  return 'Next reset moves from $from to ${words.moment(after, now)}.';
}

String holdWords(
  String service,
  RefillHold hold,
  QuotaWords words,
  DateTime now,
) => switch (hold) {
  RefillCooldown(:final until) =>
    "$service won't take a refill before ${words.moment(until, now)}.",
  RefillTooEarly() => refillTooEarly(service),
};

/// Two lines: why, and what to do.
String refillTooEarly(String service) =>
    "$service won't take a refill yet.\nTry again when it's nearly empty.";
