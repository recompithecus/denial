import 'package:material_ui/material_ui.dart';

import '../icons/shell_line_glyphs.dart';
import 'shell_theme.dart';
import 'shell_theme_roles.dart';

/// The icon of a control that someone needs to unlock, to type, or to
/// confirm who they are: a key of the PIN pad or the keyboard, the button
/// that sends a password, the way out of one of these.
///
/// No theme package draws it. A drawing from a file can be blank, faint or
/// another icon's, and nothing the shell could check rules that out. A theme
/// picks between two of Denial's own: the Material glyph [icon], or the line
/// icon that means the same, where the theme's glyphs are bare
/// (`components.glyphs`) or [lines] says so.
class ShellBuiltInIcon extends StatelessWidget {
  const ShellBuiltInIcon(
    this.icon, {
    super.key,
    required this.size,
    required this.color,
    this.lines,
  });

  final IconData icon;
  final double size;
  final Color color;

  /// Whether to draw the line icon; null follows the theme's glyphs.
  final bool? lines;

  /// The line icon for [icon], or null: then the Material glyph is drawn in
  /// every theme.
  static ShellLineGlyph? lineOf(IconData icon) => _lines[icon];

  static final Map<IconData, ShellLineGlyph> _lines = {
    Icons.backspace_outlined: ShellLineGlyph.backspace,
    Icons.backspace_rounded: ShellLineGlyph.backspace,
    Icons.check_rounded: ShellLineGlyph.check,
    Icons.close_rounded: ShellLineGlyph.close,
    Icons.arrow_forward_rounded: ShellLineGlyph.forward,
    Icons.arrow_back_rounded: ShellLineGlyph.back,
    Icons.search_rounded: ShellLineGlyph.search,
    Icons.send_rounded: ShellLineGlyph.send,
    Icons.keyboard_tab_rounded: ShellLineGlyph.next,
    Icons.keyboard_return_rounded: ShellLineGlyph.enter,
    Icons.keyboard_capslock_rounded: ShellLineGlyph.capsLock,
    Icons.keyboard_arrow_up_rounded: ShellLineGlyph.up,
    Icons.keyboard_arrow_down_rounded: ShellLineGlyph.down,
    Icons.keyboard_arrow_left_rounded: ShellLineGlyph.left,
    Icons.keyboard_arrow_right_rounded: ShellLineGlyph.right,
    Icons.language_rounded: ShellLineGlyph.language,
    Icons.space_bar_rounded: ShellLineGlyph.spaceBar,
    Icons.terminal_rounded: ShellLineGlyph.terminal,
    Icons.content_paste_rounded: ShellLineGlyph.paste,
    Icons.lock_open_rounded: ShellLineGlyph.unlock,
  };

  @override
  Widget build(BuildContext context) {
    final line = lines ?? context.shellTheme.bareGlyphs ? lineOf(icon) : null;
    return line == null
        ? Icon(icon, size: size, color: color)
        : ShellLineIcon(line, size: size, color: color);
  }
}
