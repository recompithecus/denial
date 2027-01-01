// The checked copy of a theme: every ink read where it is painted, every size
// a control needs within a floor and a limit, and Denial's own left as it is.
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

ShellThemeData _theme(
  Map<String, Object?> section, {
  double cardOpacity = 0.95,
}) {
  final tokens = ShellThemeFile.tokens(section, 'mine', []);
  return ShellThemeData(
    tokens: tokens,
    colors: tokens.colors.dark,
    cardOpacity: cardOpacity,
  );
}

Map<String, Object?> _colours(
  String ground,
  String ink, {
  String? field,
  String? third,
}) => {
  'colors': {
    'light': <String, Object?>{},
    'dark': {
      for (final name in ShellColorScheme.dark.textSurfaces.keys)
        name: name == 'surfaceContainerHigh' ? field ?? ground : ground,
      for (final name in const [
        'textPrimary',
        'panelText',
        'textSecondary',
        'textTertiary',
        'performanceWarning',
        'performanceBad',
      ])
        name: name == 'textTertiary' ? third ?? ink : ink,
    },
  },
};

void main() {
  test('Denial without a theme is its own checked copy', () {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      final theme = ShellThemeData(colors: colors);
      expect(theme.isChecked, isTrue);
      expect(identical(theme.checked, theme), isTrue);
      expect(identical(theme.trusted, theme), isTrue);
    }
  });

  test('a theme is checked once, and its copy is its own', () {
    final theme = _theme({
      'lock': {'dot': 0},
    });
    expect(theme.isChecked, isFalse);
    expect(theme.checked.isChecked, isTrue);
    expect(identical(theme.checked, theme.checked), isTrue);
    expect(identical(theme.checked.checked, theme.checked), isTrue);
    expect(theme.checked.trusted.isChecked, isTrue);
    expect(theme.tokens.lock.dot, 0);
    expect(theme.checked.tokens.lock.dot, greaterThan(0));
  });

  test('Denial\'s own sizes are within every floor and limit', () {
    final theme = _theme({
      'closing': {'words': true},
    });
    Object? sizes(ShellThemeData theme) =>
        ShellThemeFile.sectionOf(theme.tokens, complete: true);
    expect(sizes(theme.checked), sizes(theme));
    expect(theme.checked.colors, theme.colors);
  });

  test('an ink is read on a surface as it lies on another', () {
    // The third ink reaches 3:1 on black and on white, and not on the white
    // that lets some black through.
    final theme = _theme(
      _colours('#000000', '#757575', field: '#e6ffffff', third: '#949494'),
    );
    final grey = Color.alphaBlend(
      theme.colors.surfaceContainerHigh,
      const Color(0xff000000),
    );
    final mine = theme.copyWith(accent: const Color(0xff949494));
    expect(shellDrawnContrast(const Color(0xff949494), grey), lessThan(3));
    final checked = mine.checked;
    for (final ink in [checked.accentInk, checked.colors.textTertiary]) {
      expect(shellDrawnContrast(ink, grey), greaterThanOrEqualTo(3));
    }
    // One that can be read on all of them is the theme's still.
    expect(checked.colors.textPrimary, theme.colors.textPrimary);
  });

  test('cards no ink can be read on over the rest are drawn whole', () {
    final theme = _theme(
      _colours('#000000', '#757575', field: '#ffffff'),
      cardOpacity: 0.6,
    );
    final checked = theme.checked;
    expect(checked.effectiveCardOpacity, 1);
    for (final surface in checked.colors.textSurfaces.values) {
      final under = checked.cardColor(surface);
      for (final ink in [checked.colors.textPrimary, checked.accentInk]) {
        expect(shellDrawnContrast(ink, under), greaterThanOrEqualTo(3));
      }
    }
  });

  test('a mark is told by what is painted, not by what a colour says', () {
    const black = Color(0xff000000);
    const accent = Color(0xff5c5c5c);
    // Both come out as the accent on black.
    const same = Color(0x5cffffff);
    final theme = _theme({
      'closing': {'words': true},
    });
    ShellMark mark(
      Color own,
      Color ground,
      Color ink, {
      Color? off,
      Color? rest,
    }) => theme.markOn(own, ground: ground, ink: ink, off: off, rest: rest);
    Color over(Color color, Color ground) => Color.alphaBlend(color, ground);

    for (final (ink, rest) in [(accent, same), (same, accent), (same, same)]) {
      final (:fill, ink: written) = mark(black, black, ink, rest: rest);
      expect(shellContrast(over(fill, black), black), greaterThan(1.13));
      expect(
        shellDrawnContrast(written, over(fill, black)),
        greaterThanOrEqualTo(3),
      );
    }
    // An ink that is another one as painted needs no fill.
    const lilac = Color(0xffd0bcff);
    expect(mark(black, black, lilac, rest: same), (fill: black, ink: lilac));
    // A fill that comes out as the one it had while off is none.
    const white = Color(0xffffffff);
    const veil = Color(0x40ffffff);
    final grey = over(veil, black);
    final (:fill, ink: _) = mark(veil, black, white, off: grey, rest: white);
    expect(shellContrast(over(fill, black), grey), greaterThan(1.13));
    // A surface that lets the panel through is what comes out of the two.
    expect(theme.painted(white), white);
    expect(
      theme.painted(const Color(0xe6ffffff)),
      over(
        const Color(0xe6ffffff),
        theme.colors.panelBackground.withValues(alpha: 1),
      ),
    );
  });

  test('a fainter ink is whole again where it would be lost', () {
    const ink = Color(0xff000000);
    const ground = Color(0xffff6b6b);
    final theme = _theme({
      'closing': {'words': true},
    });
    expect(theme.fadedInk(ink, 0.7, [ground]), ink.withValues(alpha: 0.7));
    expect(theme.fadedInk(ink, 0, [ground]), ink);
    expect(theme.fadedInk(ground, 0.5, [ground]), ink);
    // Denial's own fades are its own.
    expect(
      const ShellThemeData().fadedInk(ink, 0, [ground]),
      ink.withValues(alpha: 0),
    );
  });
}
