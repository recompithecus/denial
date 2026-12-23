import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../launcher/launcher_providers.dart';
import '../settings/settings_controller.dart';
import '../state/shell_theme_file.dart';
import '../theme/shell_design_tokens.dart';
import '../theme/shell_theme_watch.dart';
import 'shell_icon_family.dart';

/// The icons of the theme `appearance.theme` names, followed live; null
/// draws Denial's own.
final shellIconFamilyProvider =
    NotifierProvider<ShellIconFamilyController, ShellIconFamily?>(
      ShellIconFamilyController.new,
    );

class ShellIconFamilyController extends Notifier<ShellIconFamily?> {
  late List<String> _themes;
  ShellThemeWatch? _package;
  final List<StreamSubscription<FileSystemEvent>> _inside = [];
  Timer? _burst;
  int _look = 0;

  @override
  ShellIconFamily? build() {
    _themes = ref.watch(runtimePathsProvider).shellThemeDirs();
    ref.onDispose(_stop);
    ref.listen(shellThemeFileProvider.select((choice) => choice.id), (_, id) {
      _stop();
      _follow(id);
    });
    // Every settings change looks again, as the theme's file does: it is what
    // finds a package no folder watch can see (a Nix profile switch).
    ref.listen(shellSettingsProvider, (_, _) {
      final id = ref.read(shellThemeFileProvider).id;
      if (id != ShellDesignTokens.denialId) _soon(id);
    });
    final id = ref.read(shellThemeFileProvider).id;
    scheduleMicrotask(() => _follow(id));
    return null;
  }

  /// Denial's own at once; another theme's when all of it is read, and until
  /// then the one before, so one family gives way to the next in one step.
  void _follow(String id) {
    if (!ref.mounted) return;
    if (id == ShellDesignTokens.denialId) {
      state = null;
    } else {
      unawaited(_read(id));
    }
  }

  /// A family is many files: wait until they have all come.
  void _soon(String id) {
    _burst?.cancel();
    _burst = Timer(const Duration(milliseconds: 150), () => _read(id));
  }

  void _stop() {
    _look++;
    _burst?.cancel();
    _package?.cancel();
    _package = null;
    _leaveInside();
  }

  void _leaveInside() {
    for (final watch in _inside) {
      unawaited(watch.cancel());
    }
    _inside.clear();
  }

  Future<void> _read(String id) async {
    final look = ++_look;
    bool stale() => !ref.mounted || look != _look;
    // The package's folder made, renamed or removed, then what is in it.
    final package = _package ??= ShellThemeWatch(_themes, id, () => _read(id));
    await package.arm();
    if (stale()) return;
    _leaveInside();
    ShellIconFamily? family;
    for (final themes in _themes) {
      final folder = p.join(themes, id);
      if (!await Directory(folder).exists()) continue;
      if (stale()) return;
      for (final path in [folder, p.join(folder, 'icons')]) {
        if (!Directory(path).existsSync()) continue;
        _inside.add(
          Directory(path).watch().listen((_) {
            _soon(id);
          }, onError: (Object _) {}),
        );
      }
      family = await ShellIconFamily.read(folder);
      break;
    }
    // The same files give the same family, so nothing is drawn again.
    if (!stale() && family?.key != state?.key) state = family;
  }
}
