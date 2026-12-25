// The accent marks a thing that is on, and nothing else, in a theme without
// `accentFills`. So a widget never takes the accent itself: it says what it
// stands for (ShellThemeRoles), and the things that are on are the ones named
// here. A selection, a focus, a level, a button and decoration have roles of
// their own.
import 'dart:io';

import 'package:test/test.dart';

/// Every file that shows the accent for a thing that is on, and what it is.
const _on = <String, String>{
  'denial_desktop/lib/src/desktop/desktop_dashboard_bluetooth.dart':
      'the glyph of a connected device',
  'denial_desktop/lib/src/desktop/desktop_window_frame_painter.dart':
      'the focused window\'s border',
  'denial_desktop/lib/src/features/mobile/mobile_split_window_stage.dart':
      'the focused window\'s border, side by side',
  'denial_desktop/lib/src/launcher/widgets/app_undo_bar.dart': 'the one Undo',
  'denial_desktop/lib/src/launcher/widgets/home_drawer_recent.dart':
      'the best match, which Simon wants in the accent',
  'denial_desktop/lib/src/launcher/widgets/home_page_editor.dart': 'a switch',
  'denial_desktop/lib/src/widgets/clipboard_history_card.dart':
      'the pin of a pinned clip',
  'denial_desktop/lib/src/widgets/connectivity/bluetooth_detail_controls.dart':
      'the radio\'s own button',
  'denial_desktop/lib/src/widgets/connectivity/bluetooth_device_list.dart':
      'the glyph of a connected device, and a switch',
  'denial_desktop/lib/src/widgets/connectivity/mobile_connection_dialog.dart':
      'a switch',
  'denial_desktop/lib/src/widgets/connectivity/wifi_detail_controls.dart':
      'the radio\'s own button',
  'denial_desktop/lib/src/widgets/connectivity/wifi_network_list.dart':
      'the glyph of a joined network',
  'denial_desktop/lib/src/widgets/notification_center.dart':
      'the button of a quiet mode',
  'denial_desktop/lib/src/widgets/screenshot_preview/screenshot_preview_parts.dart':
      'the one Undo',
  'denial_desktop/lib/src/widgets/osk/osk_sheet_look.dart':
      'the glyph or word of a flat key that is on: Shift, Ctrl, Alt, Super',
  'denial_desktop/lib/src/widgets/shade/quick_settings_tiles.dart':
      'the glyph of a tile',
  'denial_top_bar/lib/src/desktop_system_bar_line_look.dart':
      'Do Not Disturb, a plugin\'s mark, music that plays, an app that asks',
};

/// Files that still read the accent by its colour, and why.
const _raw = <String, String>{
  'denial_desktop/lib/src/widgets/osk/shell_osk_panel.dart':
      'the keyboard as Denial draws it',
};

final _mark = RegExp(r'\.(?:onMark|onMarkInk|onGlyph|switchedOn|accentInk)\b');
final _colour = RegExp(
  r'(?:[pP]alette|\baccent)\s*\.\s*(?:primary|onPrimary)\b|'
  r'(?:[tT]heme|ShellTheme\.of\(\s*context\s*\))\s*\.\s*accent\b|'
  r'\bcolorScheme\.(?:primary|secondary|tertiary)\w*',
);
final _comments = RegExp(r'//.*$', multiLine: true);

Map<String, String> _sources() => {
  for (final plugin in [
    'denial_desktop',
    'denial_launcher',
    'denial_top_bar',
    'denial_clock',
    'denial_pets',
    'denial_quota',
  ])
    for (final file
        in Directory('../$plugin/lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'))
            // Tools of a developer's build.
            .where((file) => !file.path.contains('color_tuning'))
            .where((file) => !file.path.contains('benchmark')))
      file.path.substring(3): file.readAsStringSync().replaceAll(_comments, ''),
};

void main() {
  final sources = _sources();
  Set<String> using(RegExp what) => {
    for (final MapEntry(:key, :value) in sources.entries)
      if (what.hasMatch(value)) key,
  };

  test('only what is on shows the accent', () {
    expect(
      using(_mark),
      _on.keys.toSet(),
      reason:
          'A thing that is on is named in _on. For a selection or a focus '
          'take focusLine or chosenInk, for a button action, for a level '
          'level or meter, for decoration tint or wash.',
    );
  });

  test('the accent is taken by its role', () {
    expect(
      using(_colour),
      _raw.keys.toSet(),
      reason: 'Take a role of ShellThemeRoles instead of the colour.',
    );
  });

  test('the guard sees each way to the accent', () {
    for (final code in [
      'theme.accent',
      'context.shellTheme.accent',
      'ShellTheme.of(context).accent',
      'palette.primary',
      'theme.accentPalette.onPrimary',
      'accent.primary',
      'Theme.of(context).colorScheme.primary',
    ]) {
      expect(_colour.hasMatch(code), isTrue, reason: code);
    }
    for (final code in ['theme.accentPalette.container', 'theme.action']) {
      expect(_colour.hasMatch(code), isFalse, reason: code);
    }
  });
}
