part of 'shell_theme_codec.dart';

/// A style without a colour: the shell's inks colour every text. A field
/// that is null inherits.
TextStyle _textStyle(ShellThemeFields f, TextStyle? d) => TextStyle(
  fontFamily: f.field('fontFamily', d?.fontFamily, const Optional(As.family)),
  fontFamilyFallback: f.field(
    'fontFamilyFallback',
    d?.fontFamilyFallback,
    const Optional(As.families),
  ),
  fontSize: f.field('fontSize', d?.fontSize, const Optional(As.textSize)),
  fontWeight: f.field('fontWeight', d?.fontWeight, const Optional(As.weight)),
  height: f.field('height', d?.height, const Optional(As.ratio)),
  letterSpacing: f.field(
    'letterSpacing',
    d?.letterSpacing,
    const Optional(As.signed),
  ),
  leadingDistribution: f.field(
    'leadingDistribution',
    d?.leadingDistribution,
    const Optional(Choice(TextLeadingDistribution.values)),
  ),
  fontFeatures: f.field(
    'fontFeatures',
    d?.fontFeatures,
    const Optional(As.features),
  ),
  decoration: f.field(
    'decoration',
    d?.decoration,
    const Optional(As.decoration),
  ),
);

EdgeInsets _insets(ShellThemeFields f, EdgeInsets d) => EdgeInsets.fromLTRB(
  f.field('left', d.left, As.length),
  f.field('top', d.top, As.length),
  f.field('right', d.right, As.length),
  f.field('bottom', d.bottom, As.length),
);

Size _size(ShellThemeFields f, Size d) => Size(
  f.field('width', d.width, As.length),
  f.field('height', d.height, As.length),
);

Offset _offset(ShellThemeFields f, Offset d) =>
    Offset(f.field('x', d.dx, As.signed), f.field('y', d.dy, As.signed));

BoxShadow _shadow(ShellThemeFields f, BoxShadow d) => BoxShadow(
  color: f.field('color', d.color, As.color),
  offset: f.object('offset', d.offset, _offset),
  blurRadius: f.field('blurRadius', d.blurRadius, As.length),
  spreadRadius: f.field('spreadRadius', d.spreadRadius, As.signed),
);

SpringDescription _spring(ShellThemeFields f, SpringDescription d) =>
    SpringDescription(
      mass: f.field('mass', d.mass, As.physics),
      stiffness: f.field('stiffness', d.stiffness, As.physics),
      damping: f.field('damping', d.damping, As.physics),
    );
