// Guards the closing words: a cross that closes a dialog is the mark of a
// ShellCloseControl, so a theme that closes with words says "Done" there.
// The crosses left are listed below with why; a new one fails this test
// until it goes through ShellCloseControl or joins the list.
import 'dart:io';

import 'package:test/test.dart';

final _cross = RegExp(r'Icons\.close(?:_rounded|_outlined)?\b');

/// Crosses that stay, by file.
const _left = <String, (int, String)>{
  // A notification's and a group's cross: drawn only where the theme does
  // not close with words; there "Clear" and "Clear all" take their place.
  'lib/src/widgets/notification_card.dart': (2, 'notification, words'),
  'lib/src/widgets/mobile_notification_group.dart': (1, 'group, words'),
  // On the wallpaper itself: a word there would have no backing.
  'lib/src/wallpaper/widgets/mobile_wallpaper_selector_surface.dart': (
    1,
    'over the wallpaper',
  ),
  'lib/src/wallpaper/widgets/wallpaper_span_controls.dart': (
    1,
    'over the wallpaper',
  ),
  // Not a close: they cancel, clear a search, decline, dismiss an inline
  // error or delete an item, and most already carry their word.
  'lib/src/widgets/lock/lock_authentication_panels.dart': (1, 'Cancel'),
  'lib/src/widgets/lock/lock_screen_editor.dart': (2, 'Cancel'),
  'lib/src/widgets/phone_trigger_points_layer.dart': (1, 'Cancel'),
  'lib/src/widgets/connectivity/connection_prompt.dart': (1, 'decline'),
  'lib/src/widgets/connectivity/mobile_data_limit_dialog.dart': (
    1,
    'Leave off',
  ),
  'lib/src/widgets/connectivity/bluetooth_detail_controls.dart': (
    1,
    'inline error',
  ),
  'lib/src/widgets/connectivity/wifi_detail_controls.dart': (1, 'inline error'),
  'lib/src/wallpaper/widgets/wallpaper_search_controls.dart': (
    1,
    'clear search',
  ),
  'lib/src/launcher/widgets/home_drawer_search_bar.dart': (1, 'clear search'),
  'lib/src/widgets/osk/osk_dictation_strip.dart': (1, 'Cancel'),
  'lib/src/widgets/clipboard_history_card.dart': (1, 'delete item'),
};

void main() {
  test('every dialog cross is a ShellCloseControl mark or listed', () {
    final unlisted = <String>[];
    final files =
        Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final path = file.path.replaceAll(r'\', '/');
      final lines = file.readAsLinesSync();
      var free = 0;
      for (var i = 0; i < lines.length; i++) {
        if (!_cross.hasMatch(lines[i])) continue;
        final before = lines.sublist(i < 4 ? 0 : i - 4, i).join('\n');
        if (!before.contains('mark:')) free++;
      }
      final allowed = _left[path]?.$1 ?? 0;
      if (free != allowed) {
        unlisted.add('$path: $free crosses, $allowed listed');
      }
    }
    expect(unlisted, isEmpty);
  });
}
