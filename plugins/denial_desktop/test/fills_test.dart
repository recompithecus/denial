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
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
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
    };

/// What lies on the wallpaper or the dimmed app itself, whose colour no theme
/// sets.
const _onTheWallpaper = {
  '09:41',
  'Sunday 20 December',
  'Discharging 80%',
  'Use password',
};

/// The words, icons and fields on the screen, and where.
List<(String, Rect)> _things(RenderBox board, Size size) => [
  for (final element
      in find
          .byWidgetPredicate(
            (widget) =>
                widget is RichText ||
                widget is ShellLineIcon ||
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
    testWidgets('$name can be read under every fill', (tester) async {
      final faults = <String>[];
      for (final MapEntry(key: package, value: (section, accent))
          in _packages.entries) {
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
        faults.addAll([
          for (final fault in await _unread(tester, size, least))
            '$package: $fault',
        ]);
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  for (final shape in ShellKeyboardShape.values) {
    testWidgets('the ${shape.name} keyboard can be read under every fill', (
      tester,
    ) async {
      final board = OskBoard(tester, _phone);
      final faults = <String>[];
      for (final MapEntry(key: package, value: (section, _))
          in _packages.entries) {
        await board.show(
          tokensOf({
            ...section,
            'fontFamily': 'Real',
            'components': {'keyboard': shape.name},
          }),
          shortcuts: true,
          language: true,
          fresh: true,
          editor: oskEditor,
          around: (child) => RepaintBoundary(key: surfaceBoard, child: child),
        );
        await board.tap('Shift');
        await board.tap('H');
        if (board.asked.isNotEmpty) {
          await board.answer(suggestions: ['help', 'here']);
        }
        final held = await tester.startGesture(board.rectOf('g').center);
        await tester.pump(const Duration(milliseconds: 60));
        faults.addAll([
          for (final fault in await _unread(tester, _phone, 2.9))
            // The held key's own cap lies under the balloon that shows it.
            if (!fault.startsWith('"g"')) '$package: $fault',
        ]);
        await held.up();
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
}
