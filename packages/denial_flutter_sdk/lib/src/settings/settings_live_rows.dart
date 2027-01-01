part of '../../plugin_settings.dart';

/// A row that shows the plugin's state or acts on it. Settings keeps no value
/// for it. A `ShellLiveSettingsPage` returns such rows, and a page with
/// buttons is a `ShellSettingsPageActions` too.
///
/// Settings draws a [SettingsMeters] as a card. The [SettingsButtons] and
/// [SettingsAction] rows after it belong to that card, until the next meters
/// or heading.
sealed class SettingsLiveRow extends SettingsEntry {
  const SettingsLiveRow(this.id, {super.label = '', super.description});

  /// Unique on the page.
  final String id;
}

/// How much something wants the user's eye.
enum SettingsTone {
  none,

  /// Something will be lost unused.
  warning,

  /// Something runs out, or has.
  bad,
}

/// Starts a group: [label] at the left, [trailing] at the right.
final class SettingsHeading extends SettingsLiveRow {
  const SettingsHeading(
    super.id, {
    required super.label,
    this.trailing = '',
    this.icon,
  });

  final String trailing;

  /// The group's mark: SVG path data in a 24 by 24 box.
  final String? icon;
}

/// A card with a level for each thing that is used up and comes back. [label]
/// says whose they are; [description] stands at the right of it.
final class SettingsMeters extends SettingsLiveRow {
  const SettingsMeters(
    super.id, {
    required super.label,
    super.description,
    required this.bars,
  });

  final List<SettingsBar> bars;
}

@immutable
final class SettingsBar {
  const SettingsBar({
    required this.label,
    required this.remaining,
    required this.value,
    this.reset = '',
    this.tone = SettingsTone.none,
    this.pace,
    this.added,
  });

  final String label;

  /// What is left, 0 to 100.
  final double remaining;

  /// [remaining] as it is written beside the bar.
  final String value;

  /// When it fills up again, as it is written beside the bar.
  final String reset;

  /// The colour of [reset]. `warning`: some will be left unused then. `bad`:
  /// it runs out before.
  final SettingsTone tone;

  /// What would be left at an even spend, 0 to 100. Settings cuts the bar
  /// there: what is past it is left over, what is missing up to it ran out
  /// early. Null draws a plain bar.
  final double? pace;

  /// How many points an action adds, on the bars of
  /// [SettingsConfirmation.after].
  final double? added;
}

/// A line of buttons on the card. One button stands at the right of the
/// card's label. Of more, the last stands apart at the right and the others
/// are one choice, with one of them [SettingsButton.selected].
final class SettingsButtons extends SettingsLiveRow {
  const SettingsButtons(super.id, {required this.buttons});

  final List<SettingsButton> buttons;
}

@immutable
final class SettingsButton {
  const SettingsButton(
    this.id, {
    required this.label,
    this.selected = false,
    this.enabled = true,
  });

  /// `SettingsPress.action` of a press.
  final String id;
  final String label;
  final bool selected;
  final bool enabled;
}

/// A row that is one button, such as spending something the user has.
final class SettingsAction extends SettingsLiveRow {
  const SettingsAction(
    super.id, {
    required super.label,
    required this.button,
    this.note = '',
    this.noteTone = SettingsTone.none,
    this.icon,
    this.confirmation,
  });

  /// At the right of the label.
  final String note;
  final SettingsTone noteTone;

  /// SVG path data in a 24 by 24 box.
  final String? icon;

  /// What the row does; its label is the row's name for a screen reader.
  final SettingsButton button;

  /// What Settings asks before it presses. Null presses at once.
  final SettingsConfirmation? confirmation;
}

/// A switch whose value the plugin keeps, not Denial's settings document.
///
/// [on] is how it is now. A press comes to the page's
/// `ShellSettingsPageActions` with [turnOn] or [turnOff] as its action; the
/// switch moves once the page has the new value. [SettingsRow] with a
/// [SwitchOption] is for a value that Denial's settings keep.
final class SettingsSwitch extends SettingsLiveRow {
  const SettingsSwitch(
    super.id, {
    required super.label,
    super.description,
    required this.on,
    this.enabled = true,
  });

  /// The `SettingsPress.action` of a press.
  static const turnOn = 'on';
  static const turnOff = 'off';

  final bool on;
  final bool enabled;
}

/// A choice whose value the plugin keeps, not Denial's settings document.
///
/// A press comes to the page's `ShellSettingsPageActions` with the picked
/// key of [choices] as its action. [SettingsRow] with a [ChoiceOption] is for
/// a value that Denial's settings keep.
final class SettingsChoice extends SettingsLiveRow {
  const SettingsChoice(
    super.id, {
    required super.label,
    super.description,
    required this.picked,
    required this.choices,
    this.enabled = true,
  });

  /// The key of [choices] in use.
  final String picked;

  /// The values, in order, each with what Settings calls it.
  final Map<String, String> choices;
  final bool enabled;
}

/// A sheet that shows what an action would do.
@immutable
final class SettingsConfirmation {
  const SettingsConfirmation({
    required this.title,
    required this.line,
    required this.confirmLabel,
    this.before = const [],
    this.after = const [],
    this.held,
  });

  final String title;

  /// One line about the outcome.
  final String line;
  final List<SettingsBar> before;
  final List<SettingsBar> after;
  final String confirmLabel;

  /// Why it cannot be done now, in place of [line]; the button is then off.
  final String? held;
}

/// A line that says how the page itself is.
final class SettingsNotice extends SettingsLiveRow {
  const SettingsNotice(
    super.id, {
    required this.text,
    this.tone = SettingsTone.none,
  });

  final String text;
  final SettingsTone tone;
}
