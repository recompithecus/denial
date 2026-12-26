// The shell theme as plain JSON for the UI sheet: every value read from
// ShellThemeData and its ShellDesignTokens, nothing typed in by hand.
import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/physics.dart';

import 'user_layer.dart';

/// `#rrggbb`, or `#rrggbbaa` when the colour is not opaque.
String hex(Color color) {
  String two(double channel) =>
      (channel * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final rgb = '#${two(color.r)}${two(color.g)}${two(color.b)}';
  return color.a >= 1 ? rgb : '$rgb${two(color.a)}';
}

double round3(double value) => (value * 1000).roundToDouble() / 1000;

int ms(Duration duration) => duration.inMilliseconds;

Map<String, Object?> step(ShellTypeStep step) => {
  'size': step.size,
  'weight': step.weight.value,
  'height': step.height,
};

Map<String, Object?> steps(ShellTypeSteps s) => {
  'display': step(s.display),
  'heading': step(s.heading),
  'title': step(s.title),
  'body': step(s.body),
  'caption': step(s.caption),
};

Map<String, Object?> textStyle(TextStyle style) => {
  'family': style.fontFamily,
  'size': style.fontSize,
  'weight': (style.fontWeight ?? FontWeight.w400).value,
  'height': style.height,
  'letterSpacing': style.letterSpacing ?? 0,
  'tabular': style.fontFeatures?.any((f) => f.feature == 'tnum') ?? false,
};

Map<String, Object?> roles(ShellTextRoles r) => {
  'base': textStyle(r.base),
  'statusClock': textStyle(r.statusClock),
  'systemBarValue': textStyle(r.systemBarValue),
  'systemBarCaption': textStyle(r.systemBarCaption),
  'shadeClock': textStyle(r.shadeClock),
  'shadeDate': textStyle(r.shadeDate),
  'lockClock': textStyle(r.lockClock),
  'lockDate': textStyle(r.lockDate),
  'lockStatus': textStyle(r.lockStatus),
  'lockChip': textStyle(r.lockChip),
  'cardTitle': textStyle(r.cardTitle),
};

Map<String, Object?> space(ShellSpace s) => {
  'unit': s.unit,
  'steps': {
    'xxs': s.xxs,
    'xs': s.xs,
    's': s.s,
    'sm': s.sm,
    'm': s.m,
    'l': s.l,
    'xl': s.xl,
  },
  'roles': {
    'inset': s.inset,
    'edge': s.edge,
    'gapGroup': s.gapGroup,
    'labelAbove': s.labelAbove,
    'labelBelow': s.labelBelow,
    'pageTop': s.pageTop,
    'gapControl': s.gapControl,
    'gapGlyph': s.gapGlyph,
    'gapLine': s.gapLine,
    'panelPad': s.panelPad,
  },
};

Map<String, Object?> density(ShellThemeData theme, ShellDensity d) {
  final radii = theme.tokens.radii;
  final base = theme.baseRadius(d);
  final hl = theme.highlightInset(d);
  return {
    'type': steps(theme.type(d)),
    'space': space(theme.space(d)),
    'highlightInset': round3(hl),
    'radius': {
      'base': round3(base),
      'nested': round3(radii.nested(base)),
      'highlight': round3(radii.highlight(base, hl)),
      'nestedInNested': round3(radii.nested(radii.nested(base))),
    },
  };
}

Map<String, Object?> radii(ShellThemeData theme) {
  final r = theme.tokens.radii;
  return {
    'raw': {
      'base': r.base,
      'panel': r.panel,
      'notification': r.notification,
      'tile': r.tile,
      'tileWide': r.tileWide,
      'chip': r.chip,
      'roundButton': r.roundButton,
      'pointerShare': r.pointerShare,
      'nestedShare': r.nestedShare,
    },
    'scaled': {
      'window': round3(theme.windowRadius),
      'panel': round3(theme.panelRadius),
      'notification': round3(theme.notificationRadius),
      'tile': round3(theme.tileRadius),
      'tileWide': round3(theme.tileWideRadius),
      'chip': round3(theme.chipRadius),
      'roundButton': round3(theme.roundButtonRadius),
    },
  };
}

Map<String, Object?> states(ShellStateStyle s) => {
  'opaqueTiers': s.opaqueTiers,
  'inFlowOutlines': s.inFlowOutlines,
  'highlightShare': s.highlightShare,
  'accentFills': s.accentFills,
  'pressTier': s.pressTier,
  'stateEchoes': s.stateEchoes,
  'veil': s.veil,
  'hover': s.hover,
  'scrim': s.scrim,
};

Map<String, Object?> spring(SpringDescription s) {
  final simulation = SpringSimulation(s, 0, 1, 0);
  // Sampled at 60 Hz until it rests, for the motion demos.
  final samples = <double>[];
  for (var frame = 0; frame <= 60; frame++) {
    samples.add(round3(simulation.x(frame / 60)));
    if (frame > 0 && simulation.isDone(frame / 60)) break;
  }
  double reach(double share) {
    for (var t = 0; t <= 2000; t++) {
      if (simulation.x(t / 1000) >= share) return t.toDouble();
    }
    return double.nan;
  }

  return {
    'mass': s.mass,
    'stiffness': s.stiffness,
    'damping': s.damping,
    'zeta': round3(s.damping / (2 * math.sqrt(s.mass * s.stiffness))),
    'ms90': reach(0.9),
    'ms99': reach(0.99),
    'frames60': samples,
  };
}

Map<String, Object?> motion(ShellMotionScale m) => {
  'pressHold': ms(m.pressHold),
  'microIn': ms(m.microIn),
  'microOut': ms(m.microOut),
  'quick': ms(m.quick),
  'settle': ms(m.settle),
  'structural': ms(m.structural),
  'liquid': m.liquid,
  'spring': spring(m.spring),
};

Map<String, Object?> curve(Curve c) => c is Cubic
    ? {'kind': 'cubic', 'a': c.a, 'b': c.b, 'c': c.c, 'd': c.d}
    : {'kind': c.runtimeType.toString()};

/// The curves [Motion] names. The theme has no curve tokens: both themes
/// share these.
Map<String, Object?> curves() => {
  'emphasized': curve(Motion.md3Emphasized),
  'decelerate': curve(Motion.md3EmphasizedDecelerate),
  'accelerate': curve(Motion.md3EmphasizedAccelerate),
  'standard': curve(Motion.standard),
  'denialEmphasized': curve(Motion.emphasized),
};

Map<String, Object?> shade(ShellShadeTokens s) => {
  'tileRadius': s.tileRadius,
  'wideGlyphBox': s.wideGlyphBox,
  'wideGlyph': s.wideGlyph,
  'smallGlyph': s.smallGlyph,
  'glyphGap': s.glyphGap,
  'lineGap': s.lineGap,
  'title': textStyle(s.title),
  'subtitle': textStyle(s.subtitle),
  'roundButtonSize': s.roundButtonSize,
  'roundButtonRadius': s.roundButtonRadius,
  'roundButtonGlyph': s.roundButtonGlyph,
  'actionGap': s.actionGap,
  'border': s.border,
  'focusBorder': s.focusBorder,
};

Map<String, Object?> scheme(ShellThemeData theme) {
  final c = theme.colors;
  return {
    'tiers': {
      'ground': hex(theme.surface(ShellSurfaceTier.ground)),
      'tier1': hex(theme.surface(ShellSurfaceTier.tier1)),
      'tier2': hex(theme.surface(ShellSurfaceTier.tier2)),
    },
    'panelGradient': [
      hex(theme.panelColor(c.panelBackground)),
      hex(theme.panelColor(c.panelBackgroundBottom)),
    ],
    'raw': {
      'background': hex(c.background),
      'panelBackground': hex(c.panelBackground),
      'panelBackgroundBottom': hex(c.panelBackgroundBottom),
      'surfaceContainerLow': hex(c.surfaceContainerLow),
      'surfaceContainer': hex(c.surfaceContainer),
      'surfaceContainerHigh': hex(c.surfaceContainerHigh),
      'surfaceContainerHighest': hex(c.surfaceContainerHighest),
      'textPrimary': hex(c.textPrimary),
      'textSecondary': hex(c.textSecondary),
      'textTertiary': hex(c.textTertiary),
      'hairline': hex(c.hairline),
      'hairlineSoft': hex(c.hairlineSoft),
      'tileOff': hex(c.tileOff),
      'chip': hex(c.chip),
      'shadow': hex(c.shadow),
      'gesturePill': hex(c.gesturePill),
    },
  };
}

/// The accent the theme paints with for each chosen colour, on [theme]'s
/// scheme, with the contrasts the floor is checked against.
List<Map<String, Object?>> accents(
  ShellThemeData theme,
  List<(String, Color)> chosen,
) {
  final tier2 = theme.colors.surfaceContainerHighest.withValues(alpha: 1);
  return [
    for (final (name, color) in chosen)
      () {
        final palette = theme.copyWith(accent: color).accentPalette;
        final accent = palette.primary;
        return {
          'name': name,
          'chosen': hex(color.withValues(alpha: 1)),
          'accent': hex(accent),
          'onAccent': hex(palette.onPrimary),
          'onTier2': round3(shellContrast(accent, tier2)),
          'onAccentContrast': round3(shellContrast(palette.onPrimary, accent)),
          'moved': accent.toARGB32() != color.withValues(alpha: 1).toARGB32(),
        };
      }(),
  ];
}

/// One theme, both appearances, at the user layer [userLayer] gives.
Map<String, Object?> themeJson(
  ShellDesignTokens tokens,
  List<(String, Color)> chosen,
) {
  final dark = userLayer(tokens, ShellColorScheme.dark);
  final light = userLayer(tokens, ShellColorScheme.light);
  return {
    'id': tokens.id,
    'fontFamily': tokens.fontFamily,
    'effectiveFont': dark.effectiveFontFamily,
    'fallbackFonts': ShellText.fallbackFontFamilies,
    'weights': {
      'regular': tokens.type.regular.value,
      'medium': tokens.type.medium.value,
    },
    'touch': density(dark, ShellDensity.touch),
    'pointer': density(dark, ShellDensity.pointer),
    'roles': roles(tokens.type.roles),
    'radii': radii(dark),
    'states': states(tokens.states),
    'motion': motion(tokens.motion),
    'shade': shade(tokens.shade),
    'accentRule': {'contrast': tokens.accent.contrast},
    'colors': {'dark': scheme(dark), 'light': scheme(light)},
    'accents': {'dark': accents(dark, chosen), 'light': accents(light, chosen)},
  };
}
