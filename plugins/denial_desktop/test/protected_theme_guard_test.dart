// What someone unlocks, types or confirms with takes its colours and sizes
// from the theme's checked copy (ShellThemeData.checked), which
// ShellTrustedControls and ShellCheckedControls hand down. Here a surface is
// built twice: in an app that has the theme, and in one that has its checked
// copy from the start. Below the scope nothing may differ. A size or a colour
// that a widget above it read from the theme and passed down does, and so
// does one that a shared child finds somewhere else, whichever file it is in.
//
// What is then painted from checked values, faded or on a fill of its own, is
// measured in fills_test.dart.
import 'dart:io';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/file_sizes.dart';
import 'support/protected_scenes.dart';
import 'support/surface_scenes.dart';

const _src = 'lib/src/';

/// Where the protected widgets are.
const _files = [
  'widgets/lock/lock_auth_buttons.dart',
  'widgets/lock/lock_authentication_panels.dart',
  'widgets/lock/lock_pin_dots.dart',
  'widgets/lock/lock_pin_frame.dart',
  'widgets/lock/lock_pin_keys.dart',
  'widgets/lock/lock_pin_pad.dart',
  'widgets/lock/lock_pin_stage.dart',
  'widgets/lock/user_verification_sheet.dart',
  'widgets/lock/encrypted_home_unlock.dart',
  'widgets/osk/osk_balloon.dart',
  'widgets/osk/osk_glyphs.dart',
  'widgets/osk/osk_sheet_look.dart',
  'widgets/osk/osk_strip_keys.dart',
  'widgets/osk/shell_osk_panel.dart',
  'widgets/osk/shell_osk_host.dart',
  'widgets/session/mobile_power_menu.dart',
  'widgets/session/power_session_surface.dart',
  'widgets/connectivity/bluetooth_detail_controls.dart',
  'widgets/connectivity/bluetooth_detail_surface.dart',
  'widgets/connectivity/bluetooth_device_list.dart',
  'widgets/connectivity/connection_prompt.dart',
  'widgets/connectivity/mobile_connection_dialog.dart',
  'widgets/connectivity/wifi_detail_controls.dart',
  'widgets/connectivity/wifi_detail_surface.dart',
  'widgets/connectivity/wifi_network_list.dart',
  'widgets/screenshot_preview/private_details_card.dart',
  'widgets/screenshot_preview/screenshot_preview_parts.dart',
  'widgets/screenshot_preview/screenshot_preview_surface.dart',
  'widgets/shade/shade_buttons.dart',
  'features/setup/first_user_setup_layer.dart',
  'features/setup/setup_recovery_key.dart',
  'launcher/widgets/home_app_menu_layer.dart',
  'desktop/desktop_app_menu_extras.dart',
];

/// Widgets of those files that no surface here shows, and why.
const _unseen = {
  'ShellOskHost':
      'its scope is keyboardScene\'s; trusted_package_test shows it',
  // Its place is a file of the system's, which no test has.
  '_SensorRing': 'the ring round the sensor while a finger is read',
};

final _class = RegExp(
  r'^class (\w+)(?:<[^>]*>)?\s+extends\s+'
  r'(?:StatelessWidget|StatefulWidget|Consumer\w*Widget)\b',
  multiLine: true,
);

/// [scene] in an app that has [change] of its theme.
SurfaceScene _in(
  SurfaceScene scene,
  ShellThemeData Function(ShellThemeData theme) change,
) => (
  name: scene.name,
  overrides: scene.overrides,
  then: scene.then,
  build: (size, props) => Builder(
    builder: (context) {
      final theme = change(context.shellTheme);
      return ShellTheme(
        data: theme,
        child: DefaultTextStyle(
          style: theme.text.base,
          child: scene.build(size, props),
        ),
      );
    },
  ),
);

/// What a tree says that is another each time it is built.
final _identity = RegExp(r'#[0-9a-f]{5}\b|SemanticsNode#\d+|@[0-9a-f]{5,}');

/// Everything the render tree says of what lies below a scope: sizes, places,
/// fills, texts and their styles.
List<String> _below() {
  final found = <String>[];
  void visit(Element element) {
    final widget = element.widget;
    if (widget is ShellTrustedControls || widget is ShellCheckedControls) {
      found.add(element.renderObject!.toStringDeep().replaceAll(_identity, ''));
      return;
    }
    element.visitChildElements(visit);
  }

  visit(find.byKey(surfaceBoard).evaluate().single);
  return found;
}

/// The first line of [one] that [other] does not have there.
String? _difference(List<String> one, List<String> other) {
  if (one.length != other.length) {
    return '${one.length} scopes, and ${other.length}';
  }
  for (final (index, text) in one.indexed) {
    if (text == other[index]) continue;
    final mine = text.split('\n'), theirs = other[index].split('\n');
    for (var line = 0; line < mine.length; line++) {
      if (line < theirs.length && mine[line] == theirs[line]) continue;
      return '${mine[line].trim()}\n  checked: '
          '${line < theirs.length ? theirs[line].trim() : 'nothing'}';
    }
  }
  return null;
}

void main() {
  final seen = <String>{};
  final themes = {
    'the least of everything': fileSections(least: true)['everything']!,
    'the most of everything': fileSections(least: false)['everything']!,
    for (final MapEntry(:key, :value) in protectedPackages.entries)
      if (value.$1.containsKey('colors')) key: value.$1,
  };
  final surfaces = {
    ...protectedSurfaces,
    for (final shape in ShellKeyboardShape.values)
      'the ${shape.name} keyboard': (
        keyboardScene(shape),
        protectedPhone,
        null,
      ),
  }..removeWhere((name, _) => name.contains('top bar'));

  for (final MapEntry(key: name, value: (scene, size, before))
      in surfaces.entries) {
    testWidgets('$name takes nothing from the theme itself', (tester) async {
      for (final MapEntry(key: theme, value: section) in themes.entries) {
        final tokens = fileTokens(section)!.withSurfaces(ShellSurfaces.opaque);
        Future<List<String>> show(
          ShellThemeData Function(ShellThemeData theme) change,
        ) async {
          await pumpSurface(
            tester,
            _in(scene, change),
            size,
            tokens,
            colors: tokens.colors.dark,
          );
          await before?.call(tester);
          await tester.pump(const Duration(seconds: 1));
          while (tester.takeException() != null) {}
          final below = _below();
          seen.addAll(
            find
                .byWidgetPredicate((_) => true)
                .evaluate()
                .map((element) => '${element.widget.runtimeType}'),
          );
          await settleSurface(tester);
          while (tester.takeException() != null) {}
          return below;
        }

        final given = await show((theme) => theme);
        expect(given, isNotEmpty, reason: 'no scope');
        final checked = await show((theme) => theme.checked);
        expect(_difference(given, checked), isNull, reason: theme);
      }
    });
  }

  test('every file with a scope is named here', () {
    final scopes =
        [
          for (final file
              in Directory(_src)
                  .listSync(recursive: true)
                  .whereType<File>()
                  .where((file) => file.path.endsWith('.dart')))
            if (file.readAsStringSync().contains(
              RegExp(r'\bShell(?:Trusted|Checked)Controls\('),
            ))
              file.path.substring(_src.length),
        ]..removeWhere(
          const {
            // These wrap a surface of one of the files above.
            'widgets/lock/lock_screen_pane.dart',
            'desktop/desktop_dashboard.dart',
            // The launcher's app menu, whose rows are its extras.
            'desktop/desktop_panel_overlay.dart',
          }.contains,
        );
    expect(_files, containsAll(scopes));
  });

  test('every protected widget is on one of these surfaces', () {
    final declared = {
      for (final file in _files)
        for (final match in _class.allMatches(
          File('$_src$file').readAsStringSync(),
        ))
          match[1]!,
    };
    expect(declared.difference(seen), _unseen.keys.toSet());
  });
}
