import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The themes this build has: Denial's own and the plugins' contributions,
/// statically supplied by the application. `appearance.theme` picks one.
final shellThemeCatalogProvider = Provider<ShellThemeCatalog>(
  (ref) => ShellThemeCatalog(const <ShellDesignTokens>[]),
);
