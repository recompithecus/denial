import 'dart:math' as math;

import 'package:denial_flutter_sdk/shell_icons.dart'
    show ShellLineGlyph, ShellLineIcon;
import 'package:flutter/widgets.dart';

/// The flat keyboard's look (ShellKeyboardShape.flat): one tier of fill for
/// the keys that type, one for the keys that act, no outlines, and one
/// outline icon family.
abstract final class OskLook {
  // Colours, type, corners, the veil and the timing come from the shell
  // theme (_SheetStyle); these are the shape's own geometry.

  /// The smallest letter and label a theme can ask for: a password is typed
  /// on these keys.
  static const leastLetter = 16.0;
  static const leastLabel = 10.0;

  /// The tallest line of text the strip has room for, and the strip's paste
  /// chip.
  static const stripLine = 42.0;
  static const chipLine = 28.0;

  /// The strongest veil under a glyph or letter, which keeps its ink.
  static const mostVeil = 0.25;

  static const letterShare = 0.72;
  static const iconSize = 24.0;
  static const iconShare = 0.68;

  /// How far each cap is drawn in from its row's top and bottom, so the
  /// gap drawn between two rows is twice the gap between two keys.
  static double capInset({required double keyGap, required double rowGap}) =>
      math.max(0.0, (2 * keyGap - rowGap) / 2);

  /// A letter's size on a cap of [size], [largest] where it has the room.
  static double letterFor(Size size, double largest) => math.min(
    math.min(largest, size.height * letterShare),
    (size.width - 8) / 0.62,
  );

  /// An icon's size on a cap of [size].
  static double iconFor(Size size) => math.max(
    12.0,
    math.min(math.min(iconSize, size.height * iconShare), size.width - 8),
  );
}

/// The keyboard's icons are the shell's own line icons.
typedef OskGlyph = ShellLineIcon;
typedef OskGlyphShape = ShellLineGlyph;
