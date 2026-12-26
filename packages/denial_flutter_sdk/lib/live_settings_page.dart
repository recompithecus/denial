/// A plugin's Settings page whose rows follow live state.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import 'plugin_settings.dart';

/// A `ShellSettingsPage` whose rows change with the plugin's state: a status,
/// an address, a count. The shell watches what [watchRows] watches through
/// its `ref` and gives Settings the page again when the rows change, so an
/// open page follows within Settings' next read. A page without it is given
/// to Settings when the shell starts and when the language changes, as
/// before.
abstract interface class ShellLiveSettingsPage {
  /// The page's rows now. The shell uses these instead of
  /// `ShellSettingsPage.rows`.
  List<SettingsEntry> watchRows(BuildContext context, WidgetRef ref);
}
