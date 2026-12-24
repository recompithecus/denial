import 'package:material_ui/material_ui.dart';

import 'shell_icons.dart';
import 'shell_line_glyphs.dart';

export 'shell_line_glyphs.dart';

/// Denial's own line icon that means what [icon] does, or null: then its
/// Material glyph is drawn in every theme.
ShellLineGlyph? shellLineIconOf(IconData icon) => _lines[icon];

final Map<IconData, ShellLineGlyph> _lines = {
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
  Icons.chevron_right_rounded: ShellLineGlyph.right,
  Icons.lock_rounded: ShellLineGlyph.lock,
  Icons.lock_outline_rounded: ShellLineGlyph.lock,
  Icons.sim_card_rounded: ShellLineGlyph.sim,
  Icons.security_rounded: ShellLineGlyph.shield,
  Icons.power_settings_new_rounded: ShellLineGlyph.power,
  Icons.restart_alt_rounded: ShellLineGlyph.restart,
  Icons.refresh_rounded: ShellLineGlyph.refresh,
  ShellIcons.restartShell: ShellLineGlyph.refresh,
  Icons.logout_rounded: ShellLineGlyph.logout,
  Icons.bedtime_rounded: ShellLineGlyph.sleep,
  Icons.ac_unit_rounded: ShellLineGlyph.hibernate,
};
