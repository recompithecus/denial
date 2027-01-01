// What sets a floating surface off, and how far a highlight stands in:
// Denial's own at each call, the theme's when it has one.
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _own = [BoxShadow(blurRadius: 5)];

ShellThemeData _theme(
  ShellElevationTokens elevation, {
  ShellByInput<double>? inset,
}) => ShellThemeData(
  tokens: ShellDesignTokens(
    id: 'floating',
    elevation: elevation,
    states: ShellStateStyle(highlightInset: inset),
  ),
);

const _set = ShellElevationTokens(
  hairline: ShellByInput(
    touch: ShellHairline(width: 2, alpha: 0.5),
    pointer: ShellHairline(width: 0, alpha: 0.5),
  ),
  shadow: ShellByInput(
    touch: ShellElevationShadow(offset: Offset(0, 10), blur: 34, alpha: 0.42),
    pointer: ShellElevationShadow(offset: Offset(0, 8), blur: 26, alpha: 0),
  ),
);

void main() {
  test("Denial's: the scheme's hairline, and each surface's own shadow", () {
    const theme = ShellThemeData();
    for (final density in ShellDensity.values) {
      expect(
        theme.floatingBorder(density),
        Border.all(color: theme.colors.hairline),
      );
      expect(theme.floatingShadow(density, own: _own), same(_own));
      expect(theme.floatingShadow(density), isEmpty);
      expect(theme.flowShadow(density), isEmpty);
    }
  });

  test("a theme's take their place, by input", () {
    final theme = _theme(_set);
    final side = theme.floatingSide(ShellDensity.touch);
    expect(side.width, 2);
    expect(side.color, theme.colors.hairline.withValues(alpha: 0.5));
    // No width is no line, and no alpha no shadow, not even the surface's.
    expect(theme.floatingBorder(ShellDensity.pointer), isNull);
    expect(theme.floatingShadow(ShellDensity.pointer, own: _own), isEmpty);
    final shadow = theme.floatingShadow(ShellDensity.touch, own: _own).single;
    expect(shadow.offset, const Offset(0, 10));
    expect(shadow.blurRadius, 34);
    expect(shadow.color.a, closeTo(0.42, 1e-6));
    expect(theme.flowShadow(ShellDensity.touch), isEmpty);
    expect(
      _theme(ShellElevationTokens(shadow: _set.shadow, inFlowShadows: true))
          .flowShadow(ShellDensity.touch),
      hasLength(1),
    );
  });

  testWidgets('a floating surface follows the theme at its density', (
    tester,
  ) async {
    Future<int> shadows(ShellThemeData theme, ShellDensity density) async {
      await tester.pumpWidget(
        ShellTheme(
          data: theme,
          child: ShellDensityScope(
            density: density,
            child: const ShellFloating(
              borderRadius: BorderRadius.zero,
              child: SizedBox.square(dimension: 10),
            ),
          ),
        ),
      );
      return find.byType(DecoratedBox).evaluate().length;
    }

    expect(await shadows(const ShellThemeData(), ShellDensity.touch), 0);
    expect(await shadows(_theme(_set), ShellDensity.touch), 1);
    expect(await shadows(_theme(_set), ShellDensity.pointer), 0);
  });

  test('a highlight fills its row, or stands in from it as a pill', () {
    const color = Color(0xff123456);
    final whole = const ShellThemeData().highlightFill(
      ShellDensity.touch,
      color: color,
      radius: 20,
    );
    expect(
      whole,
      BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
    );
    final theme = _theme(
      ShellElevationTokens.denial,
      inset: const ShellByInput(touch: 5, pointer: 3),
    );
    final pill = theme.highlightFill(
      ShellDensity.touch,
      color: color,
      radius: 20,
    );
    const row = Rect.fromLTWH(0, 0, 200, 60);
    final path = pill.getClipPath(row, TextDirection.ltr);
    expect(path.getBounds(), row.deflate(5));
    // Its corner follows the row's: 20 - 5.
    expect(path.contains(const Offset(9, 9)), isFalse);
    expect(path.contains(const Offset(10, 10)), isTrue);
  });
}
