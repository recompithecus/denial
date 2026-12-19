import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/design_language_theme.dart';

/// The themes built into this shell beside Denial's own.
const List<ShellDesignTokens> builtInShellThemes = [designLanguageTheme];

/// The themes this build has: Denial's own, the built-in ones and the
/// plugins' contributions, statically supplied by the application.
/// `appearance.theme` picks one.
final shellThemeCatalogProvider = Provider<ShellThemeCatalog>(
  (ref) => ShellThemeCatalog(builtInShellThemes),
);
