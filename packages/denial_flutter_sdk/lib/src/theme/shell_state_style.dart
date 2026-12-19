import 'package:flutter/foundation.dart';

/// The surface tiers a theme paints with, lowest first.
enum ShellSurfaceTier {
  /// The ground of a window, sheet or panel.
  ground,

  /// Groups of rows; keys that act.
  tier1,

  /// Controls inside a group; keys that type; a pressed tier-1 thing.
  tier2,
}

/// How a control that is on shows it.
enum ShellToggleStyle {
  /// The accent fills the control (Denial's tiles pour it in).
  fill,

  /// The control steps up one tier and only its glyph takes the accent.
  glyph,
}

/// What a slider's filled part is drawn in.
enum ShellSliderFill { accent, ink }

/// How a theme draws surfaces and the states on them: whether the tiers are
/// opaque, whether things in flow carry outlines, how far a highlight
/// stands in from its row, and how on, pressed and hovered things look.
@immutable
class ShellStateStyle {
  const ShellStateStyle({
    this.opaqueTiers = false,
    this.inFlowOutlines = true,
    this.highlightShare = 0,
    this.toggle = ShellToggleStyle.fill,
    this.sliderFill = ShellSliderFill.accent,
    this.stateEchoes = true,
    this.veil = 0.16,
    this.hover = 0.05,
    this.scrim = 0.28,
  });

  /// Denial's states.
  static const ShellStateStyle denial = ShellStateStyle();

  /// Tiers drawn without the panel and card opacity: tone separates them,
  /// not what shows through.
  final bool opaqueTiers;

  /// Whether cards, tiles and buttons in flow draw a hairline outline.
  final bool inFlowOutlines;

  /// How far a highlight (pressed, selected, hovered) stands in from its row
  /// on every side, as a share of the spacing unit. Zero fills the row, and
  /// two highlighted neighbours touch.
  final double highlightShare;
  final ShellToggleStyle toggle;
  final ShellSliderFill sliderFill;

  /// Whether a control repeats its own state in words ("On", "Off") under
  /// its name.
  final bool stateEchoes;

  /// Ink over a surface, as an alpha: a pressed option in a floating panel,
  /// a chosen item.
  final double veil;

  /// Ink over a surface under a pointer, as an alpha.
  final double hover;

  /// Black under a menu or folder, as an alpha.
  final double scrim;

  @override
  bool operator ==(Object other) =>
      other is ShellStateStyle &&
      other.opaqueTiers == opaqueTiers &&
      other.inFlowOutlines == inFlowOutlines &&
      other.highlightShare == highlightShare &&
      other.toggle == toggle &&
      other.sliderFill == sliderFill &&
      other.stateEchoes == stateEchoes &&
      other.veil == veil &&
      other.hover == hover &&
      other.scrim == scrim;

  @override
  int get hashCode => Object.hash(
    opaqueTiers,
    inFlowOutlines,
    highlightShare,
    toggle,
    sliderFill,
    stateEchoes,
    veil,
    hover,
    scrim,
  );
}
