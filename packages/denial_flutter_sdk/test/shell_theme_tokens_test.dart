import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/src/settings/shell_settings.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _quiet = ShellDesignTokens(
  id: 'quiet',
  fontFamily: 'Quiet Sans',
  radii: ShellRadiusScale(base: 20, panel: 30, pointerShare: 0.5),
  states: ShellStateStyle(opaqueTiers: true, highlightShare: 0.25),
);

void main() {
  test("Denial's tokens keep Denial's radii and text", () {
    const theme = ShellThemeData(cornerRadiusScale: 1.2);
    expect(identical(theme.tokens, ShellDesignTokens.denial), isTrue);
    expect(theme.tileRadius, ShellRadii.tile * 1.2);
    expect(theme.chipRadius, ShellRadii.chip * 1.2);
    expect(theme.panelRadius, ShellRadii.panel);
    expect(
      theme.text.shadeClock,
      ShellText.shadeClock.copyWith(color: theme.colors.panelText),
    );
    expect(theme.effectiveFontFamily, isEmpty);
    expect(theme.highlightInset(ShellDensity.touch), 0);
    // Without opaque tiers a tier takes the card opacity, as before.
    expect(
      theme.surface(ShellSurfaceTier.tier1),
      theme.cardColor(theme.colors.surfaceContainer),
    );
  });

  test('a theme changes radii, face, tiers and highlights', () {
    const theme = ShellThemeData(cornerRadiusScale: 1.2, tokens: _quiet);
    expect(theme.panelRadius, 30);
    expect(theme.baseRadius(ShellDensity.touch), 24);
    expect(theme.baseRadius(ShellDensity.pointer), 12);
    expect(theme.effectiveFontFamily, 'Quiet Sans');
    expect(theme.text.base.fontFamily, 'Quiet Sans');
    expect(theme.copyWith(fontFamily: 'Mine').effectiveFontFamily, 'Mine');
    expect(theme.highlightInset(ShellDensity.touch), 22 / 4);
    expect(theme.highlightInset(ShellDensity.pointer), 12 / 4);
    expect(theme.surface(ShellSurfaceTier.tier2).a, 1);
    expect(theme, isNot(const ShellThemeData(cornerRadiusScale: 1.2)));
  });

  test('a theme settles opaque or glass over the user\'s setting', () {
    ShellThemeData theme(ShellSurfaces? surfaces, ShellTransparencyMode user) =>
        ShellThemeData(
          transparencyMode: user,
          panelOpacity: 0.5,
          cardOpacity: 0.4,
          tokens: ShellDesignTokens(id: 'made-of', surfaces: surfaces),
        );
    for (final user in ShellTransparencyMode.values) {
      final own = theme(null, user);
      expect(own.transparencyMode, user);

      final opaque = theme(ShellSurfaces.opaque, user);
      expect(opaque.transparencyMode, ShellTransparencyMode.off);
      expect(opaque.backdropBlurEnabled, isFalse);
      expect(opaque.windowGlassShading, isNull);
      expect(opaque.effectivePanelOpacity, 1);
      expect(opaque.panelColor(opaque.colors.panelBackground).a, 1);
      expect(opaque.cardColor(opaque.colors.surfaceContainer).a, 1);
      for (final tier in ShellSurfaceTier.values) {
        expect(opaque.surface(tier).a, 1, reason: '$tier under $user');
      }

      final glass = theme(ShellSurfaces.glass, user);
      expect(glass.transparencyMode, ShellTransparencyMode.glass);
      expect(glass.windowGlassShading, isNotNull);

      // The user's own choice is still there for the next theme.
      expect(
        opaque.copyWith(tokens: ShellDesignTokens.denial).transparencyMode,
        user,
      );
    }
  });

  test('a highlight follows its row and never drops below nested', () {
    const radii = ShellRadiusScale(base: 21);
    expect(radii.highlight(25.2, 5.5), closeTo(19.7, 1e-9));
    expect(radii.highlight(10, 8), 5.5);
    expect(radii.nested(25.2), closeTo(13.86, 1e-9));
  });

  test('the spacing scale has seven steps of one unit', () {
    final space = ShellSpaceScale.denial.of(ShellDensity.touch);
    expect(
      [space.xxs, space.xs, space.s, space.sm, space.m, space.l, space.xl],
      [2.75, 5.5, 11, 16.5, 22, 33, 44],
    );
    expect(ShellSpaceScale.denial.of(ShellDensity.pointer).m, 12);
  });

  test('the catalog picks a theme by id and falls back to Denial', () {
    final catalog = ShellThemeCatalog(const [_quiet]);
    expect(identical(catalog.resolve('quiet'), _quiet), isTrue);
    expect(
      identical(catalog.resolve('missing'), ShellDesignTokens.denial),
      isTrue,
    );
    expect(catalog.ids, ['denial', 'quiet']);
    // A contribution cannot replace Denial's own look.
    final replaced = ShellThemeCatalog(const [
      ShellDesignTokens(id: 'denial', fontFamily: 'Other'),
    ]);
    expect(
      identical(replaced.resolve('denial'), ShellDesignTokens.denial),
      true,
    );
  });

  testWidgets('a theme without liquid motion settles liquid controls', (
    tester,
  ) async {
    late bool reduced;
    await tester.pumpWidget(
      ShellTheme(
        data: const ShellThemeData(
          tokens: ShellDesignTokens(
            id: 'still',
            motion: ShellMotionScale(liquid: false),
          ),
        ),
        child: Builder(
          builder: (context) {
            reduced = liquidMotionReducedOf(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(reduced, isTrue);
  });

  test('the accent can be the theme\'s, and says so in the settings', () {
    final settings = ShellSettings.fromJson(<String, dynamic>{
      'appearance': <String, dynamic>{'accentSource': 'theme'},
    });
    expect(settings.appearance.accentSource, ShellAccentSource.theme);
    final json = settings.toJson()['appearance'] as Map<String, Object?>;
    expect(json['accentSource'], 'theme');
    // Picking a theme leaves the source alone.
    expect(
      settings.appearance.copyWith(theme: 'quiet').accentSource,
      ShellAccentSource.theme,
    );
    expect(
      const ShellSettings().appearance.copyWith(theme: 'quiet').accentSource,
      const ShellSettings().appearance.accentSource,
    );
  });

  test('appearance.theme defaults to denial and survives a save', () {
    final settings = ShellSettings.fromJson(<String, dynamic>{});
    expect(settings.appearance.theme, 'denial');

    final picked = settings.copyWith(
      appearance: settings.appearance.copyWith(theme: 'design-language'),
    );
    final json = picked.toJson()['appearance'] as Map<String, Object?>;
    expect(json['theme'], 'design-language');
    expect(picked.differenceFrom(settings), <String, Object?>{
      'appearance': <String, Object?>{'theme': 'design-language'},
    });

    // An id this build lacks is kept, so a build that has it finds it.
    final unknown = ShellSettings.fromJson(<String, dynamic>{
      'appearance': <String, dynamic>{'theme': ' someone-elses '},
    });
    expect(unknown.appearance.theme, 'someone-elses');

    for (final bad in <Object?>[42, '', '   ', 'a\nb', 'x' * 65]) {
      final loaded = ShellSettings.fromJson(<String, dynamic>{
        'appearance': <String, dynamic>{'theme': bad},
      });
      expect(loaded.appearance.theme, 'denial', reason: '$bad');
    }
  });

  test('an ink is judged as it is drawn, over every fill under it', () {
    const surface = Color(0xff343a45);
    const faint = Color(0x60ffffff);
    // By its raw colour it would pass; what shows through it does not.
    expect(shellContrast(faint, surface), greaterThan(4.5));
    expect(shellDrawnContrast(faint, surface), lessThan(3.1));
    final tint = faint.withValues(alpha: 0.18);
    final ink = shellInkOn(faint, [surface, tint]);
    expect(ink, isNot(faint));
    expect(
      shellDrawnContrast(ink, Color.alphaBlend(tint, surface)),
      greaterThanOrEqualTo(3),
    );
    // Its own while it can be read, and the lowest fill counts as opaque.
    const red = Color(0xffff5c6c);
    expect(shellInkOn(red, const [Color(0xe6101319)]), red);
    expect(shellInkOn(red, const [red]), const Color(0xff000000));
    expect(
      shellInkOn(const Color(0xff202020), const [Color(0xff101010)]),
      const Color(0xffffffff),
    );
  });
}
