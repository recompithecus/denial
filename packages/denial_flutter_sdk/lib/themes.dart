import 'package:denial_sdk/composition.dart';

import 'src/theme/shell_design_tokens.dart';

export 'src/state/shell_theme_file.dart'
    show ShellThemeChoice, ShellThemeFileController, shellThemeFileProvider;
export 'src/theme/shell_design_tokens.dart' show ShellDesignTokens;
export 'src/theme/shell_theme_catalog.dart' show ShellThemeCatalog;
export 'src/theme/shell_theme_file.dart' show ShellThemeFile;

/// A look for the whole shell, supplied by the statically compiled plugin
/// composition. The user picks one by its [ShellDesignTokens.id] in
/// `appearance.theme`; Denial's own, `denial`, is always there and cannot be
/// replaced. Return the same [tokens] every time.
@ExtensionPoint(cardinality: ContributionCardinality.zeroOrMore)
abstract interface class ShellThemeContribution {
  ShellDesignTokens get tokens;
}
