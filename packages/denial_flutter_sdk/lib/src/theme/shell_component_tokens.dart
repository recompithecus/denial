import 'package:flutter/foundation.dart';

/// How the phone's on-screen keyboard is drawn. Every shape has the same
/// keys in the same places, takes the same touches and is as tall.
enum ShellKeyboardShape {
  /// Denial's own: rounded caps in three tones, each with an outline, bold
  /// letters, filled icons, and a box over the held key.
  outlined,

  /// Flat caps with no outlines in two tiers, the lighter for the keys that
  /// type; a pressed key swaps tiers. Line icons, a balloon joined to the
  /// held key, and only a key that is on takes the accent. Type, corners,
  /// weights and timing are the theme's.
  flat,
}

/// How a glyph beside words is drawn.
enum ShellGlyphShape {
  /// On a plate of its own.
  plate,

  /// Alone, in the second ink.
  bare,
}

/// The shapes a theme picks for whole parts of the shell, each from a list
/// of kinds the shell draws itself: a theme names a kind, it never draws.
///
/// To add a part: an enum of its kinds, Denial's own first; a field here
/// whose default is that one; and its line in `_componentTokens`
/// (shell_theme_codec_values.dart), read with [Choice].
///
/// A kind that takes values of its own gets a token class beside it, as
/// [ShellFolderTokens] has for `fill`. shell_theme_codec_test.dart fails
/// until a new field is in the file format too.
@immutable
class ShellComponentTokens {
  const ShellComponentTokens({
    this.keyboard = ShellKeyboardShape.outlined,
    this.glyphs = ShellGlyphShape.plate,
  });

  /// Denial's own shapes.
  static const ShellComponentTokens denial = ShellComponentTokens();

  /// The on-screen keyboard's sheet. The input deck's keyboard is always
  /// Denial's.
  final ShellKeyboardShape keyboard;

  /// The glyph that leads a row or a header.
  final ShellGlyphShape glyphs;
}
