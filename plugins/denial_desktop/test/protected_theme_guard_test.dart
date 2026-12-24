// What someone unlocks, types or confirms with takes its colours and sizes
// from the theme's checked copy (ShellThemeData.checked), which
// ShellTrustedControls and ShellCheckedControls hand down: never from the
// theme itself, and no ink is made fainter once it is checked. A widget that
// does either is found here, whichever theme would show it.
import 'dart:io';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/desk_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/flow_scenes.dart';
import 'support/osk_board.dart';
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

const _src = 'lib/src/';

/// The files of the protected widgets, and each place in them that sets an
/// alpha or fades something: how many, and why none of it is an ink that was
/// checked before. An ink that is to be fainter goes through
/// `ShellThemeData.fadedInk`, a button through `fadedButton`, and a fill
/// under words through `tintUnder`.
const _fades = <String, (int, String)>{
  'widgets/lock/lock_auth_buttons.dart': (
    2,
    'the fill of the field, and a sheet made whole to measure on',
  ),
  'widgets/lock/lock_authentication_panels.dart': (
    3,
    'the fill and the line round an error, the line round a hint',
  ),
  'widgets/lock/lock_pin_dots.dart': (2, 'a dot that fills, and its ripple'),
  'widgets/lock/lock_pin_fit.dart': (0, ''),
  'widgets/lock/lock_pin_frame.dart': (1, 'the dim behind the stage'),
  'widgets/lock/lock_pin_keys.dart': (3, 'keys without a fill at rest'),
  'widgets/lock/lock_pin_pad.dart': (
    3,
    'the dim, the fill of a key, and a ground made whole to measure on',
  ),
  'widgets/lock/lock_pin_stage.dart': (0, ''),
  'widgets/lock/sim_pin_lock.dart': (0, ''),
  'widgets/lock/user_verification_sheet.dart': (1, 'the dim behind the sheet'),
  'widgets/lock/encrypted_home_unlock.dart': (0, ''),
  'widgets/osk/osk_balloon.dart': (0, ''),
  'widgets/osk/osk_glyphs.dart': (0, ''),
  'widgets/osk/osk_sheet_look.dart': (
    5,
    'pressed fills, limited to OskLook.mostVeil, and a balloon that comes in',
  ),
  'widgets/osk/shell_osk_panel.dart': (
    6,
    'a sheen, a glow, and the trail of a swipe',
  ),
  'widgets/osk/shell_osk_host.dart': (0, ''),
  'widgets/session/mobile_power_menu.dart': (1, 'the fill of Power off'),
  'widgets/session/power_session_surface.dart': (1, 'the fill of Power off'),
  'widgets/connectivity/bluetooth_detail_controls.dart': (0, ''),
  'widgets/connectivity/bluetooth_detail_surface.dart': (0, ''),
  'widgets/connectivity/bluetooth_device_list.dart': (1, 'a track that is off'),
  'widgets/connectivity/connection_prompt.dart': (0, ''),
  'widgets/connectivity/mobile_connection_dialog.dart': (
    3,
    'a track that is off, the panel, and the fill of a button',
  ),
  'widgets/connectivity/wifi_detail_controls.dart': (0, ''),
  'widgets/connectivity/wifi_detail_surface.dart': (0, ''),
  'widgets/connectivity/wifi_network_list.dart': (0, ''),
  'features/setup/first_user_setup_layer.dart': (
    5,
    'the fill and line of a notice, a step that comes in, the way back that '
        'does, and a button that cannot be used, by fadedButton',
  ),
  'launcher/widgets/home_app_menu_layer.dart': (
    5,
    'the menu that comes in and goes, and the fill of a pressed row',
  ),
  'launcher/widgets/app_menu_panel.dart': (3, 'the fill of a lit row'),
};

final _fade = RegExp(
  r'\.withValues\(|\.withAlpha\(|\.withOpacity\(|'
  r'\b(?:Animated)?Opacity\(|\bFadeTransition\(',
);

/// Files whose widgets lie above the scope they build, or stand in none:
/// they read `context.checkedTheme`, and here nothing else.
const _above = {
  'launcher/widgets/home_app_menu_layer.dart': '',
  'launcher/widgets/app_menu_panel.dart': '',
  // The details button of a tile, before it, opens a page.
  'widgets/shade/shade_buttons.dart': 'class ShadeActions ',
};

final _rawRead = RegExp(
  r'\.shell(?:Theme|Colors|Tokens)\b|\bShellTheme\.of\(|\.textRoles\b',
);

/// Widgets of those files that build the scope, or only place what does.
const _owners = {
  'EncryptedHomeUnlock',
  'FirstUserSetupLayer',
  'ShellOskHost',
  'UserVerificationSheet',
  'BluetoothDetailSurface',
  'WifiDetailSurface',
  'ConnectionPrompt',
  'MobilePowerMenuLayer',
  'PowerSessionSurface',
  'PinKeypad',
  'HomeAppMenuLayer',
  'AppMenuPanel',
};

String _code(String file) =>
    File('$_src$file')
        .readAsStringSync()
        .replaceAll(RegExp(r'//.*$', multiLine: true), '');

final _class = RegExp(
  r'^class (\w+)(?:<[^>]*>)?\s+extends\s+'
  r'(?:StatelessWidget|StatefulWidget|Consumer\w*Widget)\b',
  multiLine: true,
);

SurfaceScene _named(List<({SurfaceScene scene, Size size})> scenes, String n) =>
    scenes.firstWhere((it) => it.scene.name == n).scene;

void main() {
  test('no checked ink is made fainter', () {
    for (final MapEntry(key: file, value: (count, why)) in _fades.entries) {
      expect(
        _fade.allMatches(_code(file)).length,
        count,
        reason: '$file fades: $why',
      );
    }
  });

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
          }.contains,
        );
    expect({..._fades.keys, ..._above.keys}, containsAll(scopes));
  });

  test('above a scope only the checked copy is read', () {
    for (final MapEntry(key: file, value: from) in _above.entries) {
      final code = _code(file);
      expect(
        _rawRead
            .allMatches(code.substring(code.indexOf(from)))
            .map((match) => match[0]),
        isEmpty,
        reason: file,
      );
    }
  });

  // A dot of no size: the checked copy differs from the theme.
  const raw = ShellDesignTokens(id: 'raw', lock: ShellLockTokens(dot: 0));
  final protected = {
    for (final file in _fades.keys)
      for (final match in _class.allMatches(_code(file))) match[1]!,
  }..removeAll(_owners);

  /// The protected widgets on the screen that find a theme nobody checked.
  List<String> unchecked() => [
    for (final element
        in find
            .byWidgetPredicate((it) => protected.contains('${it.runtimeType}'))
            .evaluate())
      if (!ShellTheme.of(element).isChecked) '${element.widget.runtimeType}',
  ];

  testWidgets('no protected widget is given the theme itself', (tester) async {
    final seen = <String>{};
    void look(String where) {
      expect(unchecked(), isEmpty, reason: where);
      seen.addAll(
        find
            .byWidgetPredicate((it) => protected.contains('${it.runtimeType}'))
            .evaluate()
            .map((element) => '${element.widget.runtimeType}'),
      );
    }

    for (final (scene, size) in [
      (pinScene(), const Size(608, 1344)),
      (pinScene(sim: true), const Size(608, 1344)),
      (pinScene(password: true), const Size(608, 1344)),
      (verificationScene(), const Size(608, 1344)),
      (verificationScene(pinLength: 6), const Size(608, 1344)),
      (_named(flowScenes, 'setup'), const Size(608, 1344)),
      (_named(flowScenes, 'lock-desktop'), deskSize),
      (_named(floatingScenes, 'bluetooth-dialog'), const Size(608, 1344)),
      (_named(deskScenes, 'power-session'), deskSize),
      (_named(deskScenes, 'power-menu'), const Size(608, 1344)),
      (_named(deskScenes, 'dashboard'), deskSize),
    ]) {
      await pumpSurface(tester, scene, size, raw);
      while (tester.takeException() != null) {}
      look(scene.name);
      await settleSurface(tester);
      while (tester.takeException() != null) {}
    }
    // Enough of them that a walk which finds nothing means something.
    expect(seen.length, greaterThan(20), reason: '$seen');
  });

  testWidgets('nor the keyboard', (tester) async {
    final board = OskBoard(tester, const Size(608, 1344));
    for (final shape in ShellKeyboardShape.values) {
      await board.show(
        ShellDesignTokens(
          id: 'raw',
          lock: const ShellLockTokens(dot: 0),
          components: ShellComponentTokens(keyboard: shape),
        ),
        fresh: true,
        // As its host has it (trusted_controls_test.dart).
        around: (child) => ShellTrustedControls(child: child),
      );
      expect(unchecked(), isEmpty, reason: shape.name);
    }
  });
}
