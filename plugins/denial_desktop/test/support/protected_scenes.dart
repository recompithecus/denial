// Every surface that someone unlocks, types, confirms or switches off on, and
// theme packages that are accepted and take as much from them as they can.

import 'package:denial_desktop/src/state/mobile_quick_tile_layout.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_desktop/src/widgets/connectivity/bluetooth_detail_surface.dart';
import 'package:denial_desktop/src/widgets/connectivity/connection_prompt.dart';
import 'package:denial_desktop/src/widgets/connectivity/wifi_detail_surface.dart';
import 'package:denial_desktop/src/widgets/lock/encrypted_home_unlock.dart';
import 'package:denial_desktop/src/widgets/session/power_session_surface.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_top_bar/src/strip/strip_look.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capture_scenes.dart';
import 'desk_scenes.dart';
import 'floating_scenes.dart';
import 'flow_scenes.dart';
import 'osk_board.dart';
import 'pin_reach.dart';
import 'setup_scenes.dart';
import 'surface_scenes.dart';

part 'protected_states.dart';

const protectedPhone = Size(608, 1344);

/// Every share of ink that a file may lay under ink, whole.
const _whole = <String, Object?>{
  'home': {
    'holdMenu': {'press': 1},
  },
  'shade': {'dialogTileFill': 1},
  'lock': {
    'keyRest': 1,
    'keyRestDisabled': 1,
    'keyPressed': 1,
    'keyPressedGlass': 1,
    'plainKeyPressed': 1,
    'stageScrim': 0,
  },
};

/// Dark in name, with every surface [surface] but [ground], and every ink
/// that the file check knows [ink].
Map<String, Object?> packageScheme(
  String surface,
  String ink, {
  String? ground,
  String? bottom,
  String? second,
}) => {
  'colors': {
    'light': <String, Object?>{},
    'dark': {
      for (final name in ShellColorScheme.dark.textSurfaces.keys)
        name: switch (name) {
          'background' => ground ?? surface,
          'panelBackgroundBottom' => bottom ?? surface,
          _ => surface,
        },
      for (final name in const [
        'textPrimary',
        'panelText',
        'textSecondary',
        'textTertiary',
        'performanceWarning',
        'performanceBad',
      ])
        name: name == 'textSecondary' ? second ?? ink : ink,
    },
  },
};

const lostAccent = Color(0xff1a1d23);
final protectedPackages = <String, (Map<String, Object?>, Color?)>{
  'ink on ink': (
    {
      ..._whole,
      'states': {'veil': 1, 'hover': 1, 'accentFills': false},
    },
    null,
  ),
  'ink on ink, accent fills': (
    {
      ..._whole,
      'states': {'veil': 1, 'hover': 1},
    },
    null,
  ),
  'white surfaces in the dark': (packageScheme('#ffffff', '#000000'), null),
  'the same, bare glyphs': (
    {
      ...packageScheme('#ffffff', '#000000'),
      'components': {'glyphs': 'bare'},
    },
    null,
  ),
  'the least ink, on white and black': (
    {
      ...packageScheme('#000000', '#757575', ground: '#ffffff'),
      'states': {'accentFills': false},
    },
    null,
  ),
  'an accent and the ink on it alike': (
    {
      'accent': {'contrast': 1},
    },
    // As deep as the ink a rule derives from it.
    const Color(0xff2b1a4d),
  ),
  'an accent that is a surface': (
    {
      'radii': {'base': 12},
    },
    lostAccent,
  ),
  'the same, only on what is on': (
    {
      'states': {'accentFills': false},
    },
    lostAccent,
  ),
  // status-fade: a reviewer's.
  'an accent its ink is just read on': (
    {
      'accent': {'contrast': 1},
    },
    const Color(0xff808080),
  ),
  // selected-accent: a reviewer's.
  'no veil': (
    {
      'components': {'keyboard': 'flat'},
      'states': {'veil': 0},
    },
    null,
  ),
  // space-bar: a reviewer's.
  'black surfaces, a white accent': (
    {...packageScheme('#000000', '#757575', second: '#666666')},
    const Color(0xffffffff),
  ),
  // flat-modifier: a reviewer's. No fill is 1.2:1 from black and leaves this
  // ink at 3:1.
  'an accent that is the second ink': (
    {
      ...packageScheme('#000000', '#757575', second: '#5c5c5c'),
      'accent': {'contrast': 1},
    },
    const Color(0xff5c5c5c),
  ),
  // connection-target: a reviewer's.
  'no room for the details': (
    {
      'shade': {'detailsExpandSize': 0},
    },
    null,
  ),
  // connection-text: a reviewer's.
  'the largest words of a tile': (
    {
      'shade': {
        'title': {'height': 1.8, 'fontSize': 26},
        'subtitle': {'height': 1.8, 'fontSize': 20},
        'lineGap': 12,
      },
    },
    null,
  ),
  // menu-gradient: a reviewer's.
  'a panel from black to white': (
    {
      ...packageScheme('#000000', '#757575', bottom: '#ffffff'),
      'space': {'pointerUnit': 24},
    },
    null,
  ),
};

Future<void> _digits(WidgetTester tester) async {
  for (final digit in digitKeys().take(3).toList()) {
    await tester.tapAt(rectOf(digit).center);
    await tester.pump();
  }
}

Future<void> _word(WidgetTester tester) async {
  await tester.enterText(find.byType(EditableText).first, 'half a word');
  await tester.pump();
}

Future<void> _tapWords(WidgetTester tester, String words) async {
  // Above its words a power button has its disc.
  final at = tester.getCenter(find.text(words).first);
  await tester.tapAt(words == 'Restart' ? at - const Offset(0, 50) : at);
  await tester.pump(const Duration(milliseconds: 600));
}

/// Opens what can be done with the device or network called [name].
Future<void> _details(WidgetTester tester, String name) async {
  final details = find.bySemanticsLabel(
    RegExp('details.*$name|$name.*details'),
  );
  await tester.tap(details.first);
  await tester.pump(const Duration(milliseconds: 600));
}

class _Details implements DesktopAppDetailsReader {
  @override
  Future<DesktopAppDetails> load(DesktopApp app) async =>
      const DesktopAppDetails(
        installer: FlatpakInstaller('org.mozilla.firefox', systemWide: true),
      );
}

/// No store to ask: the real ones are programs of the host's, which may be
/// there and answer after the menu is up.
class NoStores extends AppStorePages {
  const NoStores();

  @override
  Future<AppStorePage?> find(DesktopAppInstaller? installer) async => null;
}

/// [scene] with every app one that can be uninstalled.
SurfaceScene removable(SurfaceScene scene) => (
  name: scene.name,
  overrides: () => [
    ...scene.overrides(),
    desktopAppDetailsReaderProvider.overrideWithValue(_Details()),
    appStorePagesProvider.overrideWithValue(const NoStores()),
  ],
  build: scene.build,
  then: scene.then,
);

/// A finger resting on the first [row].
Future<void> _press(WidgetTester tester, String row) async {
  final rows = find.byWidgetPredicate(
    (widget) => '${widget.runtimeType}' == row,
  );
  final finger = await tester.startGesture(tester.getCenter(rows.first));
  holdPointer(finger.cancel);
  await tester.pump(const Duration(milliseconds: 300));
}

/// A part of the top bar's strip in each state it can be lit in.
final SurfaceScene _strip = (
  name: 'strip',
  overrides: () => const [],
  then: null,
  build: (size, props) => ShellDensityScope(
    density: ShellDensity.pointer,
    child: Builder(
      builder: (context) {
        final look = StripLook.of(context);
        return Center(
          child: ColoredBox(
            color: look.ground,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (name, light) in [
                  ('Pressed', look.highlight(pressed: true)),
                  ('Hovered', look.highlight(hovered: true)),
                  ('Focused', look.highlight(focused: true)),
                  ('Open', look.highlight(selected: true)),
                ])
                  Container(
                    decoration: light,
                    padding: const EdgeInsets.all(8),
                    child: Text(name, style: look.text),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  ),
);

/// Setup's next page, past one that waits for a network.
Future<void> _next(WidgetTester tester) async {
  final skip = find.text('Skip');
  await tester.tap(skip.evaluate().isEmpty ? find.text('Next') : skip);
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

/// Setup's password, typed twice: the same, or not and so refused.
Future<void> _passwords(WidgetTester tester, {required bool same}) async {
  await _toFields(tester);
  await _next(tester);
  final fields = find.byType(EditableText);
  await tester.enterText(fields.at(0), 'half a word');
  await tester.enterText(fields.at(1), same ? 'half a word' : 'half a wo');
  await tester.pump();
  await _next(tester);
}

Future<void> _toFields(WidgetTester tester) async {
  while (find.text('Username').evaluate().isEmpty) {
    await _next(tester);
  }
  await _word(tester);
}

SurfaceScene _prompt({required bool phone}) => (
  name: 'prompt',
  overrides: () => const [],
  then: null,
  build: (size, props) {
    final prompt = ConnectionPrompt(
      title: 'Pair with Keyboard?',
      message: 'Check that it shows 456789.',
      fieldLabel: 'Code',
      controller: TextEditingController(text: '1234'),
      focusNode: FocusNode(),
      error: 'Wrong code',
      cancelLabel: 'Deny',
      onCancel: () {},
      submitLabel: 'Allow',
      onSubmit: () {},
    );
    return Center(
      child: Builder(
        // The dialog it lies on.
        builder: (context) => Container(
          width: 520,
          color: context.shellColors.panelBackground,
          child: !phone
              ? prompt
              : QuickTileDialogGrid(
                  geometry: const QuickTileGridGeometry(
                    column: 120,
                    gutter: 12,
                    capsule: 72,
                  ),
                  child: prompt,
                ),
        ),
      ),
    );
  },
);

final SurfaceScene _bluetoothOnTheDesk = (
  name: 'bluetooth',
  overrides: () => [bluetoothProvider.overrideWith(SceneBluetooth.new)],
  then: null,
  build: (size, props) => ProviderScope(
    overrides: [
      effectiveShellPresentationProvider.overrideWithValue(
        ReferenceShellProfile.desktop,
      ),
    ],
    child: BluetoothDetailSurface(onClose: () {}),
  ),
);

SurfaceScene _named(
  List<({SurfaceScene scene, Size size})> scenes,
  String name,
) => scenes.firstWhere((it) => it.scene.name == name).scene;

final protectedSurfaces =
    <String, (SurfaceScene, Size, Future<void> Function(WidgetTester)?)>{
      'the PIN pad': (pinScene(rejected: true), protectedPhone, _digits),
      'the SIM pad': (pinScene(sim: true), protectedPhone, _digits),
      'the password': (
        pinScene(password: true, wrong: 'Wrong password'),
        protectedPhone,
        _word,
      ),
      'the desk\'s lock': (_named(flowScenes, 'lock-desktop'), deskSize, _word),
      'an app\'s password': (verificationScene(), protectedPhone, _word),
      'an app\'s PIN': (
        verificationScene(pinLength: 6),
        protectedPhone,
        _digits,
      ),
      'a prompt': (_prompt(phone: false), protectedPhone, null),
      'a prompt on the phone': (_prompt(phone: true), protectedPhone, null),
      'Bluetooth on the phone': (
        _named(floatingScenes, 'bluetooth-dialog'),
        protectedPhone,
        null,
      ),
      'Bluetooth on the desk': (_bluetoothOnTheDesk, deskSize, null),
      'Wi-Fi on the phone': (
        _named(floatingScenes, 'wifi-dialog'),
        protectedPhone,
        null,
      ),
      'Wi-Fi on the desk': (_named(floatingScenes, 'wifi'), deskSize, null),
      'the power menu': (
        _named(deskScenes, 'power-menu'),
        const Size(700, 1195),
        null,
      ),
      'the desk\'s power menu': (
        _named(deskScenes, 'power-session'),
        deskSize,
        null,
      ),
      'setup': (_named(flowScenes, 'setup'), protectedPhone, _toFields),
      'an app\'s menu under a pointer': (
        _named(deskScenes, 'app-menu'),
        deskSize,
        null,
      ),
      'an app\'s menu under a finger': (
        _named(deskScenes, 'app-menu-touch'),
        surfacePortrait,
        (tester) => _press(tester, '_AppMenuRow'),
      ),
      'an app\'s menu, with a way to uninstall': (
        removable(_named(deskScenes, 'app-menu')),
        deskSize,
        null,
      ),
      'that menu asking before it does': (
        removable(_named(deskScenes, 'app-menu')),
        deskSize,
        (tester) => _tapWords(tester, 'Uninstall'),
      ),
      'the hold menu asking before it uninstalls': (
        removable(surfaceScenes.firstWhere((it) => it.name == 'home-hold')),
        protectedPhone,
        (tester) => _tapWords(tester, 'Uninstall'),
      ),
      'a device\'s details on the phone': (
        _named(floatingScenes, 'bluetooth-dialog'),
        protectedPhone,
        (tester) => _details(tester, 'Headphones'),
      ),
      'a network\'s details on the phone': (
        _named(floatingScenes, 'wifi-dialog'),
        protectedPhone,
        (tester) => _details(tester, 'Harbour'),
      ),
      'a network\'s password on the phone': (
        _named(floatingScenes, 'wifi-dialog'),
        protectedPhone,
        (tester) => _tapWords(tester, 'Harbour 5G'),
      ),
      'a network\'s password on the desk': (
        _named(floatingScenes, 'wifi'),
        deskSize,
        (tester) => _tapWords(tester, 'Harbour 5G'),
      ),
      'the power menu asking before it restarts': (
        _named(deskScenes, 'power-menu'),
        const Size(700, 1195),
        (tester) => _tapWords(tester, 'Restart'),
      ),
      'the hold menu under a finger': (
        surfaceScenes.firstWhere((scene) => scene.name == 'home-hold'),
        protectedPhone,
        (tester) => _press(tester, '_MenuRow'),
      ),
      'the top bar\'s strip': (_strip, deskSize, null),
      ...protectedStates,
    };

/// The keyboard in its host's scope, in [shape] whatever the theme's is.
SurfaceScene keyboardScene(
  ShellKeyboardShape shape, {
  bool shortcuts = true,
  String? clipboard,
  DenialInputMethodPanel candidates = DenialInputMethodPanel.empty,
}) => (
  name: 'keyboard',
  overrides: () => const [],
  then: null,
  build: (size, props) => Builder(
    builder: (context) {
      final theme = context.shellTheme;
      return ShellTheme(
        data: theme.copyWith(tokens: _shaped(theme.tokens, shape)),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: size.width,
            height:
                ReferenceShellMetrics.edgePanelHeight(
                  size,
                  shortcuts: true,
                  shape: (split: false, height: 1),
                ) -
                ReferenceShellMetrics.oskHandleHeight,
            child: ShellTrustedControls(
              child: Builder(
                builder: (context) => ColoredBox(
                  color: context.shellColors.panelBackground,
                  child: ShellOskPanel(
                    layoutName: 'English (US)',
                    onNextLayout: () {},
                    split: false,
                    shortcuts: shortcuts,
                    onShortcutsChanged: (_) {},
                    clipboardPreview: clipboard,
                    onPasteClipboard: clipboard == null ? null : () {},
                    inputMethodPanel: candidates,
                    onKey: (_) {},
                    onPredict: (_) {},
                    predictions: const Stream.empty(),
                    textInputState: oskEditor,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  ),
);

ShellDesignTokens _shaped(ShellDesignTokens own, ShellKeyboardShape shape) =>
    ShellDesignTokens(
      id: own.id,
      fontFamily: own.fontFamily,
      colors: own.colors,
      type: own.type,
      space: own.space,
      radii: own.radii,
      surfaces: own.surfaces,
      states: own.states,
      elevation: own.elevation,
      motion: own.motion,
      shade: own.shade,
      accent: own.accent,
      closing: own.closing,
      home: own.home,
      lock: own.lock,
      notifications: own.notifications,
      recents: own.recents,
      components: ShellComponentTokens(
        keyboard: shape,
        glyphs: own.components.glyphs,
      ),
    );
