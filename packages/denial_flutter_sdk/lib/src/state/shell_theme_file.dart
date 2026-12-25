import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../icons/shell_icon_family.dart';
import '../launcher/launcher_providers.dart';
import '../settings/settings_controller.dart';
import '../theme/shell_design_tokens.dart';
import '../theme/shell_state_style.dart' show ShellSurfaces;
import '../theme/shell_theme_files.dart';
import '../theme/shell_theme_watch.dart';

/// The theme the shell shows: the id, and the tokens of its theme file when
/// it has one, with what that file makes surfaces of, the icons it brings
/// and the accent it suggests, which hold without tokens too. While [searching] nobody has
/// looked for the file yet.
typedef ShellThemeChoice = ({
  String id,
  ShellDesignTokens? file,
  ShellSurfaces? surfaces,
  ShellIconFamily? icons,
  Color? accent,
  bool searching,
});

/// `appearance.theme` with its theme file, followed live. A newly picked id
/// is announced once its file was looked for, so the shell goes from one look
/// to the next without showing Denial's between them.
final shellThemeFileProvider =
    NotifierProvider<ShellThemeFileController, ShellThemeChoice>(
      ShellThemeFileController.new,
    );

class ShellThemeFileController extends Notifier<ShellThemeChoice> {
  late ShellThemeFiles _files;
  ShellThemeWatch? _watch;
  bool _looking = false;
  bool _lookAgain = false;

  String get _picked => ref.read(shellSettingsProvider).appearance.theme;

  @override
  ShellThemeChoice build() {
    _files = ShellThemeFiles(ref.watch(runtimePathsProvider).shellThemeDirs());
    // Every settings change looks again, not only another theme: it is what
    // finds a theme whose change no folder watch can see (a Nix profile
    // switch). An unchanged file changes nothing.
    ref.listen(shellSettingsProvider, (_, _) => _look());
    ref.onDispose(_stopWatching);
    final id = _picked;
    final searching = id != ShellDesignTokens.denialId;
    if (searching) scheduleMicrotask(_look);
    return (
      id: id,
      file: null,
      surfaces: null,
      icons: null,
      accent: null,
      searching: searching,
    );
  }

  void _stopWatching() {
    _watch?.cancel();
    _watch = null;
  }

  /// One look at a time; a change during one is followed by another.
  Future<void> _look() async {
    _lookAgain = true;
    if (_looking) return;
    _looking = true;
    try {
      while (_lookAgain && ref.mounted) {
        _lookAgain = false;
        await _lookOnce();
      }
    } finally {
      _looking = false;
    }
  }

  Future<void> _lookOnce() async {
    final id = _picked;
    if (id == ShellDesignTokens.denialId) {
      // Built in, never a file: nothing to read or to watch.
      _stopWatching();
      state = (
        id: id,
        file: null,
        surfaces: null,
        icons: null,
        accent: null,
        searching: false,
      );
      return;
    }
    if (_watch?.id != id) {
      _stopWatching();
      _watch = ShellThemeWatch(_files.folders, id, _look);
    }
    await _watch?.arm();
    final file = await _files.read(id);
    if (ref.mounted && id == _picked) {
      state = (
        id: id,
        file: file,
        surfaces: _files.surfacesOf(id),
        icons: _files.iconsOf(id),
        accent: _files.accentOf(id),
        searching: false,
      );
    }
  }
}
