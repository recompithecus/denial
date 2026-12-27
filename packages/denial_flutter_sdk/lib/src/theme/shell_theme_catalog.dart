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

  /// The theme [id] names: [file], the theme file of that id, else this
  /// build's, else Denial's own. `denial` is always the built-in one. An
  /// unknown id is logged once, and not while its file is still [searching].
  ShellDesignTokens resolve(
    String id, {
    ShellDesignTokens? file,
    bool searching = false,
  }) {
    if (file != null && file.id == id && id != ShellDesignTokens.denialId) {
      return file;
    }
    final theme = _themes[id];
    if (theme != null) return theme;
    if (id.isNotEmpty && !searching && _reported.add(id)) {
      debugPrint(
        'Denial theme "$id" has no file and is not in this build '
        '(${_themes.keys.join(', ')}); using "${ShellDesignTokens.denialId}".',
      );
    }
    return ShellDesignTokens.denial;
  }
}
