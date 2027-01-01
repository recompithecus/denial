import 'dart:math' show Random;

/// The names the engine gets for the fonts of theme packages: their text
/// fonts, and the ones their icons are made into. Only the shell writes them.
///
/// They differ each time the shell starts, and no theme file may name one
/// ([isEngineFont]): it would reach another package's font, also where the
/// shell draws none.
abstract final class ShellEngineFonts {
  static final String _run = Random.secure().nextInt(1 << 32).toRadixString(16);

  static String text(int index) => 'theme-font-$_run-$index';

  static String icons(int index) => 'theme-icons-$_run-$index';
}

/// Whether [family] is, or reads like, a name of [ShellEngineFonts]. The
/// engine finds a family whatever its case.
bool isEngineFont(String? family) =>
    family != null &&
    const [
      'theme-font-',
      'theme-icons-',
    ].any(family.trim().toLowerCase().startsWith);
