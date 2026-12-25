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
  SettingsNotice() => {
    ..._shown(row, 'notice'),
    'text': row.text,
    'tone': row.tone.name,
  },
};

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
  'refilled': ?bar.refilled,
};

Map<String, Object> _confirmation(SettingsConfirmation confirmation) => {
  'title': confirmation.title,
  'line': confirmation.line,
  'before': confirmation.before.map(_bar).toList(),
  'after': confirmation.after.map(_bar).toList(),
  'confirmLabel': confirmation.confirmLabel,
  'held': ?confirmation.held,
};
