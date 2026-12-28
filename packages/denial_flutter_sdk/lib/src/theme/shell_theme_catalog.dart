import 'package:flutter/foundation.dart';

import 'shell_design_tokens.dart';

/// The themes one build of the shell has: Denial's own and the ones its
/// plugins contribute. `appearance.theme` names one by id.
@immutable
class ShellThemeCatalog {
  ShellThemeCatalog(Iterable<ShellDesignTokens> contributed)
    : _themes = <String, ShellDesignTokens>{
        ShellDesignTokens.denialId: ShellDesignTokens.denial,
        for (final theme in contributed)
          if (theme.id != ShellDesignTokens.denialId) theme.id: theme,
      };

  final Map<String, ShellDesignTokens> _themes;

  static final Set<String> _reported = <String>{};

  /// Every theme's id, Denial's first.
  Iterable<String> get ids => _themes.keys;

  /// The theme [id] names, or Denial's own when the build has none by that
  /// name. An unknown id is logged once.
  ShellDesignTokens resolve(String id) {
    final theme = _themes[id];
    if (theme != null) return theme;
    if (id.isNotEmpty && _reported.add(id)) {
      debugPrint(
        'Denial theme "$id" is not in this build '
        '(${_themes.keys.join(', ')}); using "${ShellDesignTokens.denialId}".',
      );
    }
    return ShellDesignTokens.denial;
  }
}
