import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/themes.dart';

/// The theme in the theme.json that SECTION names, to run a test with a real
/// package's look too; null without one.
ShellDesignTokens? sectionTheme() {
  final path = Platform.environment['SECTION'];
  if (path == null) return null;
  final text = File(path).readAsStringSync();
  final id = (jsonDecode(text) as Map)['id'] as String;
  final parts = ShellThemeFile.parts(text, id, []);
  return ShellThemeFile.tokens(parts.shell, id, [], surfaces: parts.surfaces);
}
