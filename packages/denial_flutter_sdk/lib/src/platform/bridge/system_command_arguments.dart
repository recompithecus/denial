import 'dart:convert';

/// The limits deniald's system-command decoder holds every argument list to
/// (`compositor/src/bin/deniald/flutter_runtime/system_command.rs`): at most
/// 64 arguments, each 1 to 4,096 bytes of UTF-8 with no NUL, 64 KiB in all
/// with the 13-byte header. An empty argument is refused.
abstract final class SystemCommandArguments {
  static const int headerBytes = 1 + 8 + 4;
  static const int maxBytes = 64 * 1024;
  static const int maxArguments = 64;
  static const int maxArgumentBytes = 4096;

  /// Whether deniald accepts [argv] as a system command's arguments; a
  /// launch with arguments it would refuse never leaves the shell.
  static bool accepted(List<String> argv) {
    if (argv.length > maxArguments) return false;
    var size = headerBytes;
    for (final argument in argv) {
      final encoded = utf8.encode(argument);
      if (encoded.isEmpty ||
          encoded.length > maxArgumentBytes ||
          encoded.contains(0)) {
        return false;
      }
      size += 4 + encoded.length;
      if (size > maxBytes) return false;
    }
    return true;
  }
}
