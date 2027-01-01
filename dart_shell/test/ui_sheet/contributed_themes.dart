// The themes the UI sheet exports and draws beside Denial's own: the build's
// ShellThemeContribution providers, as the application passes them to
// ReferenceDesktop. Empty in the fork; tools/ui-sheet/add-themes.sh writes a
// theme repository's providers here before the sheet's export runs.
import 'package:denial_flutter_sdk/themes.dart';

const List<ShellThemeContribution> contributedThemes = [];
