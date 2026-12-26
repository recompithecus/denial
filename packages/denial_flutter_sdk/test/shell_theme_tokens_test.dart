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
}
