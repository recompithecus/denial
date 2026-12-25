import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The themes this build has: Denial's own and the plugins' contributions,
/// statically supplied by the application. `appearance.theme` picks one.
final shellThemeCatalogProvider = Provider<ShellThemeCatalog>(
  (ref) => ShellThemeCatalog(const <ShellDesignTokens>[]),
);

/// The tokens `appearance.theme` picks now: a theme file's, else a compiled
/// theme's, else Denial's own. Follows the setting and the file.
ShellDesignTokens watchShellDesignTokens(WidgetRef ref) {
  final choice = ref.watch(shellThemeFileProvider);
  return ref
      .watch(shellThemeCatalogProvider)
      .resolve(
        choice.id,
        file: choice.file,
        surfaces: choice.surfaces,
        searching: choice.searching,
      );
}
