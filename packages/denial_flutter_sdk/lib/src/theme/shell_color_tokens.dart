import 'package:flutter/widgets.dart';

import 'shell_color_scheme.dart';

/// A theme's colours for both appearances. Which one shows is the user's
/// choice, so a theme has both.
@immutable
class ShellColorTokens {
  const ShellColorTokens({
    this.light = ShellColorScheme.light,
    this.dark = ShellColorScheme.dark,
  });

  /// Denial's colours.
  static const ShellColorTokens denial = ShellColorTokens();

  final ShellColorScheme light;

  /// Also what is dark in both appearances: the app drawer's sheet and the
  /// window switcher's chrome.
  final ShellColorScheme dark;

  ShellColorScheme of(Brightness brightness) => switch (brightness) {
    Brightness.light => light,
    Brightness.dark => dark,
  };
}
