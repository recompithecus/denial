import '../../plugin_settings.dart';

/// [row] as `settings.plugins.get` gives it to Settings; see "Plugin settings
/// pages" in docs/protocol/control-v1.md.
Map<String, Object?> describeLiveRow(SettingsLiveRow row) => switch (row) {
  SettingsHeading() => {
    ..._shown(row, 'heading'),
    'trailing': row.trailing,
    'icon': ?row.icon,
  },
  SettingsMeters() => {
    ..._shown(row, 'meters'),
    'bars': row.bars.map(_bar).toList(),
  },
  SettingsButtons() => {
    ..._shown(row, 'actions'),
    'buttons': [
      for (final button in row.buttons)
        {..._button(button), 'selected': button.selected},
    ],
  },
  SettingsAction() => {
    ..._shown(row, 'action'),
    'button': _button(row.button),
    'note': row.note,
    'noteTone': row.noteTone.name,
    'icon': ?row.icon,
    'confirm': ?switch (row.confirmation) {
      null => null,
      final confirmation => _confirmation(confirmation),
    },
  },
  // Both are an `action` with more to it: a Settings that does not know
  // switches and choices draws a button that does the same.
  SettingsSwitch(:final on) => {
    ..._shown(row, 'action'),
    'button': {
      'id': on ? SettingsSwitch.turnOff : SettingsSwitch.turnOn,
      'label': on ? 'Turn off' : 'Turn on',
      'enabled': row.enabled,
    },
    'note': on ? 'On' : 'Off',
    'noteTone': SettingsTone.none.name,
    'on': on,
  },
  SettingsChoice(:final choices, :final picked) => {
    ..._shown(row, 'action'),
    'button': {
      'id': _after(choices.keys.toList(), picked),
      'label': 'Change',
      'enabled': row.enabled && choices.length > 1,
    },
    'note': choices[picked] ?? picked,
    'noteTone': SettingsTone.none.name,
    'choices': [
      for (final MapEntry(:key, :value) in choices.entries)
        {'value': key, 'label': value},
    ],
    'picked': picked,
  },
  SettingsNotice() => {
    ..._shown(row, 'notice'),
    'text': row.text,
    'tone': row.tone.name,
  },
};

/// The value after [picked], and the first one after the last.
String _after(List<String> values, String picked) => values.isEmpty
    ? picked
    : values[(values.indexOf(picked) + 1) % values.length];

/// What every row has. Settings keeps no value for these.
Map<String, Object?> _shown(SettingsLiveRow row, String kind) => {
  'id': row.id,
  'label': row.label,
  'description': row.description,
  'kind': kind,
  'initial': null,
};

Map<String, Object> _button(SettingsButton button) => {
  'id': button.id,
  'label': button.label,
  'enabled': button.enabled,
};

Map<String, Object> _bar(SettingsBar bar) => {
  'label': bar.label,
  'remaining': bar.remaining,
  'value': bar.value,
  'reset': bar.reset,
  'tone': bar.tone.name,
  'pace': ?bar.pace,
  'added': ?bar.added,
};

Map<String, Object> _confirmation(SettingsConfirmation confirmation) => {
  'title': confirmation.title,
  'line': confirmation.line,
  'before': confirmation.before.map(_bar).toList(),
  'after': confirmation.after.map(_bar).toList(),
  'confirmLabel': confirmation.confirmLabel,
  'held': ?confirmation.held,
};
