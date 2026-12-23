import 'package:flutter/foundation.dart';

/// The shapes a theme picks for whole parts of the shell, each from a list
/// of kinds the shell draws itself: a theme names a kind, it never draws.
///
/// To add a part: an enum of its kinds, Denial's own first; a field here
/// whose default is that one; and its line in `_componentTokens`
/// (shell_theme_codec_values.dart), read with [Choice]:
///
/// ```dart
/// keyboard: f.field(
///   'keyboard',
///   d.keyboard,
///   const Choice(ShellKeyboardShape.values),
/// ),
/// ```
///
/// A kind that takes values of its own gets a token class beside it, as
/// [ShellFolderTokens] has for `fill`. shell_theme_codec_test.dart fails
/// until a new field is in the file format too.
@immutable
class ShellComponentTokens {
  const ShellComponentTokens();

  /// Denial's own shapes.
  static const ShellComponentTokens denial = ShellComponentTokens();
}
