import 'package:flutter/foundation.dart';

import 'glass_configuration.dart';
import 'shell_density.dart';

/// The surface tiers a theme paints with, lowest first.
enum ShellSurfaceTier {
  /// The ground of a window, sheet or panel.
  ground,

  /// Groups of rows; keys that act.
  tier1,

  /// Controls inside a group; keys that type; a pressed tier-1 thing.
  tier2,
}

/// What a theme makes its surfaces of, whatever the user's transparency
/// setting is.
enum ShellSurfaces {
  /// Each in its own colour, with nothing showing through.
  opaque,

  /// Glass, as the user tuned it.
  glass;

  ShellTransparencyMode get transparencyMode => switch (this) {
    opaque => ShellTransparencyMode.off,
    glass => ShellTransparencyMode.glass,
  };
}

/// How a theme draws surfaces and the states on them: whether the tiers are
/// opaque, whether things in flow carry outlines, how far a highlight
/// stands in from its row, and how on, pressed and hovered things look.
@immutable
class ShellStateStyle {
  const ShellStateStyle({
    this.opaqueTiers = false,
    this.inFlowOutlines = true,
    this.highlightShare = 0,
    this.highlightInset,
    this.accentFills = true,
    this.pressTier = false,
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

  /// The same as a length for a finger and for a pointer; it goes before
  /// [highlightShare].
  final ShellByInput<double>? highlightInset;

  /// Whether the accent fills areas: a tile that is on, a slider's filled
  /// part, a primary button. Without, those take the upper tier or ink, and
  /// the accent marks only the glyph of a thing that is on.
  final bool accentFills;

  /// Whether a pressed control steps up one tier, held at least
  /// the motion scale's `pressHold`.
  final bool pressTier;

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
      other.highlightInset == highlightInset &&
      other.accentFills == accentFills &&
      other.pressTier == pressTier &&
      other.stateEchoes == stateEchoes &&
      other.veil == veil &&
      other.hover == hover &&
      other.scrim == scrim;

  @override
  int get hashCode => Object.hash(
    opaqueTiers,
    inFlowOutlines,
    highlightShare,
    highlightInset,
    accentFills,
    pressTier,
    stateEchoes,
    veil,
    hover,
    scrim,
  );
}
