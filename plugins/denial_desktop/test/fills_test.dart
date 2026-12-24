// What a theme file may set and what the shell writes on it: every word, icon
// and field of the surfaces someone unlocks, types, confirms or switches off
// on, under the strongest fills a file that is accepted can give, measured in
// the pixels drawn round it.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_desktop/src/state/mobile_quick_tile_layout.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/connectivity/bluetooth_detail_surface.dart';
import 'package:denial_desktop/src/widgets/connectivity/connection_prompt.dart';
import 'package:denial_desktop/src/widgets/osk/osk_glyphs.dart' show OskGlyph;
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/tokens.dart' show ShellMediaColors;
import 'package:denial_top_bar/src/strip/strip_look.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/desk_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/flow_scenes.dart';
import 'support/osk_board.dart';
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

const _phone = Size(608, 1344);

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
Map<String, Object?> _scheme(String surface, String ink, {String? ground}) => {
  'colors': {
    'light': <String, Object?>{},
    'dark': {
      for (final name in ShellColorScheme.dark.textSurfaces.keys)
        name: name == 'background' ? ground ?? surface : surface,
      for (final name in const [
        'textPrimary',
        'panelText',
        'textSecondary',
        'textTertiary',
        'performanceWarning',
        'performanceBad',
      ])
        name: ink,
    },
  },
};

const _lost = Color(0xff1a1d23);
final _packages = <String, (Map<String, Object?>, Color?)>{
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
  'white surfaces in the dark': (_scheme('#ffffff', '#000000'), null),
  'the same, bare glyphs': (
    {
      ..._scheme('#ffffff', '#000000'),
      'components': {'glyphs': 'bare'},
    },
    null,
  ),
  'the least ink, on white and black': (
    {
      ..._scheme('#000000', '#757575', ground: '#ffffff'),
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
    _lost,
  ),
  'the same, only on what is on': (
    {
      'states': {'accentFills': false},
    },
    _lost,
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

/// A finger resting on the first [row].
Future<void> _press(WidgetTester tester, String row) async {
  final rows = find.byWidgetPredicate(
    (widget) => '${widget.runtimeType}' == row,
  );
  final finger = await tester.startGesture(tester.getCenter(rows.first));
  addTearDown(finger.cancel);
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

Future<void> _toFields(WidgetTester tester) async {
  while (find.text('Username').evaluate().isEmpty) {
    final skip = find.text('Skip');
    await tester.tap(skip.evaluate().isEmpty ? find.text('Next') : skip);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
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

final _surfaces =
    <String, (SurfaceScene, Size, Future<void> Function(WidgetTester)?)>{
      'the PIN pad': (pinScene(rejected: true), _phone, _digits),
      'the SIM pad': (pinScene(sim: true), _phone, _digits),
      'the password': (
        pinScene(password: true, wrong: 'Wrong password'),
        _phone,
        _word,
      ),
      'the desk\'s lock': (_named(flowScenes, 'lock-desktop'), deskSize, _word),
      'an app\'s password': (verificationScene(), _phone, _word),
      'an app\'s PIN': (verificationScene(pinLength: 6), _phone, _digits),
      'a prompt': (_prompt(phone: false), _phone, null),
      'a prompt on the phone': (_prompt(phone: true), _phone, null),
      'Bluetooth on the phone': (
        _named(floatingScenes, 'bluetooth-dialog'),
        _phone,
        null,
      ),
      'Bluetooth on the desk': (_bluetoothOnTheDesk, deskSize, null),
      'Wi-Fi on the phone': (
        _named(floatingScenes, 'wifi-dialog'),
        _phone,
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
      'setup': (_named(flowScenes, 'setup'), _phone, _toFields),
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
      'the hold menu under a finger': (
        surfaceScenes.firstWhere((scene) => scene.name == 'home-hold'),
        _phone,
        (tester) => _press(tester, '_MenuRow'),
      ),
      'the top bar\'s strip': (_strip, deskSize, null),
    };

/// What lies on the wallpaper itself, whose colour no theme sets.
const _onTheWallpaper = {'09:41', 'Sunday 20 December', 'Discharging 80%'};

/// The words, icons and fields on the screen, and where.
List<(String, Rect)> _things(RenderBox board, Size size) => [
  for (final element
      in find
          .byWidgetPredicate(
            (widget) =>
                widget is RichText ||
                widget is ShellLineIcon ||
                widget is OskGlyph ||
                widget is EditableText,
          )
          .evaluate())
    if (element.renderObject case final RenderBox box
        when box.attached && box.hasSize && _shown(element))
      (
        switch (element.widget) {
          final RichText text => text.text.toPlainText(),
          final widget => '${widget.runtimeType}',
        },
        MatrixUtils.transformRect(
          box.getTransformTo(board),
          Offset.zero & box.size,
        ).intersect(Offset.zero & size),
      ),
];

/// Not faded out, as setup's way back is on its first page.
bool _shown(Element element) {
  var shown = true;
  element.visitAncestorElements((ancestor) {
    shown = switch (ancestor.widget) {
      final Opacity it => it.opacity > 0,
      final AnimatedOpacity it => it.opacity > 0,
      final FadeTransition it => it.opacity.value > 0,
      final Visibility it => it.visible,
      _ => true,
    };
    return shown;
  });
  return shown;
}

/// The things whose lightest and darkest points are closer than [least].
Future<List<String>> _unread(
  WidgetTester tester,
  Size size,
  double least,
) async {
  final board = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(surfaceBoard),
  );
  final things = _things(board, size);
  return (await tester.runAsync(() async {
    final image = await board.toImage();
    final pixels = (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    final faults = <String>[];
    for (final (name, rect) in things) {
      if (name.trim().isEmpty ||
          _onTheWallpaper.contains(name) ||
          rect.width < 3 ||
          rect.height < 3) {
        continue;
      }
      var low = 1.0, high = 0.0;
      for (var y = rect.top.floor(); y < rect.bottom.ceil(); y++) {
        for (var x = rect.left.floor(); x < rect.right.ceil(); x++) {
          final at = (y * image.width + x) * 4;
          if (x >= image.width || y >= image.height) continue;
          final light = Color.fromARGB(
            255,
            pixels.getUint8(at),
            pixels.getUint8(at + 1),
            pixels.getUint8(at + 2),
          ).computeLuminance();
          low = math.min(low, light);
          high = math.max(high, light);
        }
      }
      final contrast = (high + 0.05) / (low + 0.05);
      if (contrast < least) {
        faults.add('"$name" at $rect: ${contrast.toStringAsFixed(2)}');
      }
    }
    image.dispose();
    return faults;
  }))!;
}

void main() {
  setUpAll(() async {
    // A face with room round its strokes, not the test font's squares.
    final font = File(
      '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/'
      'RobotoFlex.ttf',
    );
    await ui.loadFontFromList(font.readAsBytesSync(), fontFamily: 'Real');
  });
  for (final MapEntry(key: name, value: (scene, size, before))
      in _surfaces.entries) {
    for (final MapEntry(key: package, value: (section, accent))
        in _packages.entries) {
      testWidgets('$name can be read: $package', (tester) async {
        // Opaque: what shows through a panel is the user's to set.
        final tokens = tokensOf(section).withSurfaces(ShellSurfaces.opaque);
        await pumpSurface(
          tester,
          (
            name: scene.name,
            overrides: scene.overrides,
            then: scene.then,
            build: (size, props) => Builder(
              builder: (context) => ShellTheme(
                data: accent == null
                    ? context.shellTheme
                    : context.shellTheme.copyWith(accent: accent),
                child: scene.build(size, props),
              ),
            ),
          ),
          size,
          tokens,
          face: 'Real',
          colors: tokens.colors.dark,
          backdrop: const Color(0xff101319),
        );
        await before?.call(tester);
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        while (tester.takeException() != null) {}
        // The small letters under a digit are Denial's own 2.7 on white.
        final least = name.endsWith('pad') ? 2.6 : 2.9;
        final faults = await _unread(tester, size, least);
        await settleSurface(tester);
        while (tester.takeException() != null) {}
        expect(faults, isEmpty, reason: faults.join('\n'));
      });
    }
  }

  testWidgets(
    'the way from an app\'s PIN to its password is in the keys\' ink',
    (tester) async {
      for (final tokens in [
        ShellDesignTokens.denial,
        for (final (section, _) in _packages.values) tokensOf(section),
      ]) {
        for (final colors in [tokens.colors.dark, tokens.colors.light]) {
          await pumpSurface(
            tester,
            verificationScene(pinLength: 6),
            _phone,
            tokens,
            colors: colors,
          );
          while (tester.takeException() != null) {}
          final digit = tester.widget<Text>(find.text('5')).style!.color;
          final link = tester.widget<Text>(find.text('Use password'));
          expect(link.style!.color, digit);
          expect(digit, ShellMediaColors.lightForeground);
          await settleSurface(tester);
          while (tester.takeException() != null) {}
        }
      }
    },
  );

  for (final shape in ShellKeyboardShape.values) {
    testWidgets('the ${shape.name} keyboard can be read under every fill', (
      tester,
    ) async {
      final board = OskBoard(tester, _phone);
      final faults = <String>[];
      for (final MapEntry(key: package, value: (section, accent))
          in _packages.entries) {
        final tokens = tokensOf({
          ...section,
          'fontFamily': 'Real',
          'components': {'keyboard': shape.name},
        });
        await board.show(
          tokens,
          colors: tokens.colors.dark,
          shortcuts: true,
          language: true,
          fresh: true,
          editor: oskEditor,
          around: (child) => Builder(
            builder: (context) => ShellTheme(
              data: accent == null
                  ? context.shellTheme
                  : context.shellTheme.copyWith(accent: accent),
              child: RepaintBoundary(
                key: surfaceBoard,
                // The sheet, which the panel round the keyboard draws.
                child: ColoredBox(
                  color: context.shellColors.panelBackground,
                  child: child,
                ),
              ),
            ),
          ),
        );
        // On: the accent on the caps.
        bool there(String key) => board.drawn.any((cap) => cap.label == key);
        final held = ['Control', 'Alt', 'Super'].where(there).toList();
        expect(held, isNotEmpty);
        for (final key in [...held, 'Shift']) {
          await board.tap(key);
        }
        expect(board.drawn.where((cap) => cap.on), isNotEmpty);
        await board.rest();
        faults.addAll([
          for (final fault in await _unread(tester, _phone, 2.9))
            '$package, keys on: $fault',
        ]);
        for (final key in held) {
          await board.tap(key);
        }
        await board.tap(there('H') ? 'H' : 'h');
        if (board.asked.isNotEmpty) {
          await board.answer(suggestions: ['help', 'here']);
        }
        final finger = await tester.startGesture(
          board.rectOf(there('G') ? 'G' : 'g').center,
        );
        await tester.pump(const Duration(milliseconds: 60));
        faults.addAll([
          for (final fault in await _unread(tester, _phone, 2.9))
            // The held key's own cap lies under the balloon that shows it.
            if (!fault.toLowerCase().startsWith('"g"')) '$package: $fault',
        ]);
        await finger.up();
        await board.rest();
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  test('plain Denial keeps every colour of its own', () {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      for (final accent in [
        _lost,
        const Color(0xfff4eff4),
        colors.background,
      ]) {
        final theme = ShellThemeData(colors: colors, accent: accent);
        const clear = Color(0x10808080);
        expect(theme.accentInk, theme.accent);
        expect(theme.caret, theme.accent);
        expect(theme.inactiveInk, colors.glyphInactive);
        expect(theme.inkOn(clear, [colors.background]), clear);
        expect(theme.tintUnder(clear, [clear], colors.background), clear);
        expect(
          theme.selectionOn(clear, ink: clear, field: colors.background),
          clear,
        );
      }
    }
  });

  test('a suggested accent is an ink that can be read, near its own hue', () {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      for (final accent in [
        _lost,
        const Color(0xffffffff),
        colors.background,
      ]) {
        final ink = shellAccentInk(accent, colors);
        for (final surface in colors.textSurfaces.values) {
          expect(
            shellDrawnContrast(ink, surface.withValues(alpha: 1)),
            greaterThanOrEqualTo(3),
          );
        }
      }
    }
    // One that can be read stays as it was suggested.
    const lilac = Color(0xffc7b7fa);
    expect(shellAccentInk(lilac, ShellColorScheme.dark), lilac);
  });

  // Light keys on black under a light theme, whose pad does not say so.
  testWidgets('a pad in an ink its theme\'s background is not for', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      surfaceScenes.firstWhere((scene) => scene.name == 'pinpad'),
      _phone,
      tokensOf({
        'closing': {'words': true},
      }),
      colors: ShellColorScheme.light,
    );
    final letters = tester.widget<Text>(find.text('ABC')).style!.color!;
    expect(
      shellDrawnContrast(letters, const Color(0xff000000)),
      greaterThanOrEqualTo(3),
    );
    await settleSurface(tester);
  });
}
