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

ShellComponentTokens _componentTokens(
  ShellThemeFields f,
  ShellComponentTokens d,
) => ShellComponentTokens(
  keyboard: f.field(
    'keyboard',
    d.keyboard,
    const Choice(ShellKeyboardShape.values),
  ),
  topBar: f.field('topBar', d.topBar, const Choice(ShellTopBarShape.values)),
  glyphs: f.field('glyphs', d.glyphs, const Choice(ShellGlyphShape.values)),
);

ShellElevationTokens _elevationTokens(
  ShellThemeFields f,
  ShellElevationTokens d,
) => ShellElevationTokens(
  hairline: f.optionalObject('hairline', d.hairline, _byInput(_hairline)),
  shadow: f.optionalObject('shadow', d.shadow, _byInput(_elevationShadow)),
  inFlowShadows: f.field('inFlowShadows', d.inFlowShadows, As.flag),
);

ShellHairline _hairline(ShellThemeFields f, ShellHairline? d) => ShellHairline(
  width: f.field('width', d?.width, As.outline),
  alpha: f.field('alpha', d?.alpha, As.share),
);

ShellElevationShadow _elevationShadow(
  ShellThemeFields f,
  ShellElevationShadow? d,
) => ShellElevationShadow(
  offset: f.object('offset', d?.offset ?? Offset.zero, _offset),
  blur: f.field('blur', d?.blur, As.length),
  alpha: f.field('alpha', d?.alpha, As.share),
);

/// An object for a finger and one for a pointer, `{"touch": …, "pointer":
/// …}`, or one object for both.
ShellByInput<T> Function(ShellThemeFields, ShellByInput<T>?)
_byInput<T extends Object>(T Function(ShellThemeFields f, T? d) read) =>
    (f, d) {
      if (!f.gives('touch') && !f.gives('pointer')) {
        return ShellByInput.both(read(f, d?.touch));
      }
      final touch = f.optionalObject('touch', d?.touch, read);
      final pointer = f.optionalObject('pointer', d?.pointer, read);
      if (touch == null || pointer == null) {
        f.check(false, 'touch and pointer come together');
      }
      return ShellByInput(touch: touch!, pointer: pointer!);
    };

ShellCurveScale _curveScale(ShellThemeFields f, ShellCurveScale d) =>
    ShellCurveScale(
      standard: f.field('standard', d.standard, const Optional(As.curve)),
      emphasized: f.field('emphasized', d.emphasized, const Optional(As.curve)),
      decelerate: f.field('decelerate', d.decelerate, const Optional(As.curve)),
      accelerate: f.field('accelerate', d.accelerate, const Optional(As.curve)),
    );

SpringDescription _spring(ShellThemeFields f, SpringDescription d) {
  final spring = SpringDescription(
    mass: f.field('mass', d.mass, As.ratio),
    stiffness: f.field('stiffness', d.stiffness, As.stiffness),
    damping: f.field('damping', d.damping, As.damping),
  );
  // It settles: its slowest part dies away by at least 1 per second, or it
  // keeps the screen redrawing. For mass 1, damping >= 2 and stiffness >=
  // damping - 1. The pair, so a file that gives one value is checked with
  // Denial's other.
  final SpringDescription(:mass, :stiffness, :damping) = spring;
  f.check(
    damping >= 2 * mass && stiffness >= damping - mass,
    'the spring never settles: its slowest decay is under 1 per second',
  );
  return spring;
}
