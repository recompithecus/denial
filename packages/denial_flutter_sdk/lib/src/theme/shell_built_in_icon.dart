import 'package:material_ui/material_ui.dart';

import '../icons/shell_line_icon.dart';
import 'shell_theme.dart';
import 'shell_theme_roles.dart';

/// The icon of a control that someone needs to unlock, to type, or to
/// confirm who they are: a key of the PIN pad or the keyboard, the button
/// that sends a password, the way out of one of these. So is the icon of one that
/// deletes or removes something at the first tap.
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
    this.color,
    this.lines,
  });

  final IconData icon;
  final double size;

  /// The surrounding [IconTheme]'s when null, as [Icon] has it.
  final Color? color;

  /// Whether to draw the line icon; null follows the theme's glyphs.
  final bool? lines;

  @override
  Widget build(BuildContext context) {
    final line = lines ?? context.shellTheme.bareGlyphs;
    return line && ShellLineIcon.draws(icon)
        ? ShellLineIcon(
            icon,
            size: size,
            color: color ?? IconTheme.of(context).color!,
          )
        : Icon(icon, size: size, color: color);
  }
}
