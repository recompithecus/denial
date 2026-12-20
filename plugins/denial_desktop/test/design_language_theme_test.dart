import 'package:denial_desktop/src/core/shell_themes.dart';
import 'package:denial_desktop/src/theme/design_language_theme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/painting.dart';
import 'package:test/test.dart';

void main() {
  const theme = ShellThemeData(
    accent: Color(0xffd0bcff),
    cornerRadiusScale: 1.2,
    tokens: designLanguageTheme,
  );

  test('appearance.theme design-language picks it', () {
    final catalog = ShellThemeCatalog(builtInShellThemes);
    expect(
      identical(catalog.resolve('design-language'), designLanguageTheme),
      isTrue,
    );
    expect(catalog.ids, ['denial', 'design-language']);
  });

  test('the type scale has two weights and the spec sizes', () {
    final touch = theme.type(ShellDensity.touch);
    final pointer = theme.type(ShellDensity.pointer);
    expect(
      [
        touch.display,
        touch.heading,
        touch.title,
        touch.body,
        touch.caption,
      ].map((step) => step.size),
      [34, 26, 20, 16, 14],
    );
    expect(
      [
        pointer.display,
        pointer.heading,
        pointer.title,
        pointer.body,
      ].map((step) => step.size),
      [22, 17, 14, 12],
    );
    final roles = designLanguageTheme.type.roles;
    final weights = {
      for (final style in [
        roles.base,
        roles.statusClock,
        roles.systemBarValue,
        roles.systemBarCaption,
        roles.shadeClock,
        roles.shadeDate,
        roles.lockDate,
        roles.lockStatus,
        roles.lockChip,
        roles.cardTitle,
      ])
        style.fontWeight ?? FontWeight.w400,
    };
    expect(weights, {FontWeight.w400, FontWeight.w500});
  });

  test('spacing, radii and highlights follow the spec', () {
    expect(theme.space(ShellDensity.touch).m, 22);
    expect(theme.space(ShellDensity.pointer).m, 12);
    expect(theme.highlightInset(ShellDensity.touch) * 2, 11);
    expect(theme.highlightInset(ShellDensity.pointer) * 2, 6);
    expect(theme.baseRadius(ShellDensity.touch), closeTo(25.2, 1e-9));
    expect(theme.baseRadius(ShellDensity.pointer), closeTo(12.6, 1e-9));
    // Keys: nested in the pointer base, 6.9 lp at roundness 1.2.
    final radii = designLanguageTheme.radii;
    expect(
      theme.scaledRadius(radii.nested(radii.baseFor(ShellDensity.pointer))),
      closeTo(6.93, 0.01),
    );
    // The undo bar is a floating panel: R.
    expect(theme.notificationRadius, closeTo(25.2, 1e-9));
  });

  test("Simon's accent passes the floor as it is", () {
    expect(theme.accent, const Color(0xffd0bcff));
    final tier2 = theme.colors.surfaceContainerHighest.withValues(alpha: 1);
    expect(shellContrast(theme.accent, tier2), greaterThanOrEqualTo(4.5));
    expect(
      shellContrast(theme.accentPalette.onPrimary, theme.accent),
      greaterThanOrEqualTo(4.5),
    );
  });
}
