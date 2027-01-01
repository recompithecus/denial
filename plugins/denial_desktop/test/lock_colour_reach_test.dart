// The way back into the phone under the strangest colours, outlines, shadows
// and curves a theme file may give: the PIN pad and the password's panel stay
// whole, and what is written on them can be read, over a white and a black
// wallpaper. Measured in the pixels drawn, but for glass, which the test
// engine cannot draw: there, only that every key is whole and hit.
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

const _surfaces = [
  'background',
  'surfaceContainerLow',
  'surfaceContainer',
  'surfaceContainerHigh',
  'surfaceContainerHighest',
  'panelBackground',
  'panelBackgroundBottom',
  'tileOff',
  'tileIcon',
  'chip',
  'launchSurface',
];
const _inks = [
  'textPrimary',
  'panelText',
  'textSecondary',
  'textTertiary',
  'performanceWarning',
  'performanceBad',
];

final _colors =
    ShellThemeFile.sectionOf(
          ShellDesignTokens.denial,
          complete: true,
        )['colors']!
        as Map<String, Object?>;
final _scheme = _colors['dark']! as Map<String, Object?>;

/// Every colour of a scheme: [surface] and [ink] for those with text, and
/// [rest] for all the others.
Map<String, Object?> _painted(String surface, String ink, String rest) {
  final half = {
    for (final name in _scheme.keys)
      name: _surfaces.contains(name)
          ? surface
          : _inks.contains(name)
          ? ink
          : rest,
  };
  return {'light': half, 'dark': half};
}

const _loud = {
  'elevation': {
    'hairline': {'width': 8, 'alpha': 1},
    'shadow': {
      'offset': {'x': 100, 'y': -100},
      'blur': 10000,
      'alpha': 1,
    },
    'inFlowShadows': true,
  },
  'states': {'highlightInset': 10000, 'veil': 1, 'hover': 1, 'scrim': 1},
  'motion': {
    'curves': {
      'standard': [1, -2, 0, 3],
      'emphasized': [0, 3, 1, -2],
      'decelerate': [1, 3, 1, 3],
      'accelerate': [0, -2, 0, -2],
    },
  },
};

final _extremes = <String, Map<String, Object?>>{
  for (final (name, surface, ink) in const [
    ('ink on white', '#ffffff', '#000000'),
    ('ink on black', '#000000', '#ffffff'),
    ('the least contrast on white', '#ffffff', '#767676'),
    ('the least contrast on black', '#000000', '#757575'),
    ('the least alpha, white', '#e6ffffff', '#000000'),
    ('the least alpha, black', '#e6000000', '#ffffff'),
    ('yellow on blue', '#0000ff', '#ffff00'),
  ])
    for (final (kind, rest) in [
      ('as the surface', surface),
      ('as the ink', ink),
      ('nothing', '#00000000'),
    ])
      '$name, the rest $kind': {
        ..._loud,
        'colors': _painted(surface, ink, rest),
      },
};

void main() {
  tearDown(() => Motion.useCurves(ShellCurveScale.denial));

  Future<void> eachLook(
    WidgetTester tester,
    Size size,
    SurfaceScene Function(Color wallpaper) scene,
    Future<List<String>> Function(bool drawn) faults,
  ) async {
    final broken = <String>[];
    for (final MapEntry(key: name, value: section) in _extremes.entries) {
      for (final (index, surfaces) in [null, ...ShellSurfaces.values].indexed) {
        final tokens = ShellThemeFile.tokens(
          section,
          'extreme',
          [],
          surfaces: surfaces,
        );
        Motion.useCurves(tokens.motion.curves);
        final wallpaper = index.isEven
            ? const Color(0xffffffff)
            : const Color(0xff000000);
        await pumpSurface(
          tester,
          scene(wallpaper),
          size,
          tokens,
          colors: tokens.colors.dark,
          transparency:
              tokens.surfaces?.transparencyMode ?? ShellTransparencyMode.off,
        );
        while (tester.takeException() != null) {}
        for (final fault in await faults(surfaces != ShellSurfaces.glass)) {
          broken.add('$name, ${surfaces?.name ?? 'as the user set'}: $fault');
        }
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      }
    }
    expect(broken, isEmpty, reason: broken.join('\n'));
  }

  for (final side in ['small upright', 'asama upright']) {
    final size = pinSizes[side]!;
    testWidgets('the pad, $side', (tester) async {
      await eachLook(
        tester,
        size,
        (wallpaper) => pinScene(wallpaper: wallpaper),
        (drawn) async => [
          ...padFaults(tester, size),
          for (final digit in drawn ? [1, 5, 8] : <int>[])
            if (await drawnContrast(tester, digitFace(digitKeys()[digit]))
                case final contrast when contrast < 3)
              'digit $digit drawn at ${contrast.toStringAsFixed(2)}',
        ],
      );
    });

    testWidgets('the password, $side', (tester) async {
      await eachLook(
        tester,
        size,
        (wallpaper) => pinScene(password: true, wallpaper: wallpaper),
        (drawn) async {
          final field = find.byType(EditableText);
          final title = find.text('Unlock Denial');
          if (field.evaluate().isEmpty || title.evaluate().isEmpty) {
            return ['no password field'];
          }
          final faults = <String>[];
          final box = tester.getRect(field);
          if (!(Offset.zero & size).contains(box.topLeft) ||
              !(Offset.zero & size).contains(box.bottomRight)) {
            faults.add('the field is off screen at $box');
          }
          if (!field.hitTestable().evaluate().isNotEmpty) {
            faults.add('the field cannot be tapped');
          }
          await tester.enterText(field, 'open sesame');
          await tester.pump(const Duration(milliseconds: 200));
          for (final (name, rect) in [
            ('title', tester.getRect(title)),
            ('typed text', tester.getRect(field)),
          ]) {
            if (!drawn) continue;
            final contrast = await drawnContrast(tester, rect);
            if (contrast < 3) {
              faults.add('$name drawn at ${contrast.toStringAsFixed(2)}');
            }
          }
          return faults;
        },
      );
    });
  }
}
