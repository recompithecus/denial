import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/desktop_app_details.dart';
import '../runtime_paths.dart';

/// Removes an AppImage app. The AppImage goes to the user's trash, as the
/// freedesktop.org Trash specification describes, so a file manager can
/// restore it; its desktop entry and the icons it installed are deleted.
/// Only the AppImage itself and files in the user's data directory
/// (`~/.local/share`) change.
class AppImageRemoval {
  AppImageRemoval({required this.paths, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final RuntimePaths paths;
  final DateTime Function() _clock;

  static const List<String> _iconExtensions = ['.png', '.svg', '.svgz', '.xpm'];

  String get _applications => p.join(paths.dataHome, 'applications');

  /// Removes the app; returns why it could not, or null when it is gone.
  Future<String?> remove(AppImageInstaller installer) async {
    if (!p.isWithin(paths.homeDir, installer.path) ||
        !p.isWithin(_applications, installer.desktopPath)) {
      return 'The AppImage is not the user\'s own';
    }
    final failure = await trash(installer.path);
    if (failure != null) return failure;
    final icons = await _iconsOf(installer);
    try {
      await File(installer.desktopPath).delete();
    } on PathNotFoundException {
      // Already gone.
    } on FileSystemException catch (error) {
      return 'The AppImage is in the trash, but its entry stays: '
          '${error.message}';
    }
    for (final icon in icons) {
      try {
        await File(icon).delete();
      } on FileSystemException {
        // An icon left behind shows nowhere without its entry.
      }
    }
    return null;
  }

  /// Moves [path] into the trash of the user's data directory: an info file
  /// that remembers where it was and when it went, then the file itself.
  /// The info file is created first and exclusively, so two removals never
  /// take the same name.
  Future<String?> trash(String path) async {
    final trash = p.join(paths.dataHome, 'Trash');
    final files = p.join(trash, 'files');
    final info = p.join(trash, 'info');
    try {
      await Directory(files).create(recursive: true);
      await Directory(info).create(recursive: true);
    } on FileSystemException catch (error) {
      return 'No trash: ${error.message}';
    }
    final name = p.basename(path);
    for (var copy = 1; copy < 1000; copy += 1) {
      final candidate = copy == 1
          ? name
          : '${p.basenameWithoutExtension(name)}.$copy${p.extension(name)}';
      final record = File(p.join(info, '$candidate.trashinfo'));
      try {
        await record.create(exclusive: true);
      } on FileSystemException {
        continue;
      }
      final target = p.join(files, candidate);
      try {
        if (await FileSystemEntity.type(target, followLinks: false) !=
            FileSystemEntityType.notFound) {
          await record.delete();
          continue;
        }
        await record.writeAsString(trashInfo(path, _clock()), flush: true);
        await File(path).rename(target);
        return null;
      } on FileSystemException catch (error) {
        await _deleteQuietly(record);
        // EXDEV: the trash is on another file system.
        return error.osError?.errorCode == 18
            ? 'The AppImage is on another drive than the trash'
            : 'Could not move the AppImage to the trash: ${error.message}';
      }
    }
    return 'The trash has too many files named $name';
  }

  /// The `.trashinfo` text for [path], deleted at [when] (local time, as
  /// the specification asks).
  static String trashInfo(String path, DateTime when) {
    String two(int value) => value.toString().padLeft(2, '0');
    final date =
        '${when.year.toString().padLeft(4, '0')}-${two(when.month)}-'
        '${two(when.day)}T${two(when.hour)}:${two(when.minute)}:'
        '${two(when.second)}';
    return '[Trash Info]\nPath=${Uri.file(path).path}\nDeletionDate=$date\n';
  }

  /// The icon files the app's entry names that live in the user's data
  /// directory: a path there, or a name in `icons/` or in an icon theme
  /// under it. None while another of the user's entries uses the same icon.
  Future<List<String>> _iconsOf(AppImageInstaller installer) async {
    final icon = installer.icon;
    if (icon == null || icon.isEmpty) return const [];
    if (await _sharedIcon(icon, installer.desktopPath)) return const [];
    if (p.isAbsolute(icon)) {
      final path = p.normalize(icon);
      return p.isWithin(paths.dataHome, path) &&
              await FileSystemEntity.type(path, followLinks: false) ==
                  FileSystemEntityType.file
          ? [path]
          : const [];
    }
    if (icon.contains('/') || icon.startsWith('.')) return const [];
    final root = p.join(paths.dataHome, 'icons');
    final found = <String>[];
    Future<void> look(String directory) async {
      for (final extension in _iconExtensions) {
        final candidate = p.join(directory, '$icon$extension');
        if (await FileSystemEntity.type(candidate, followLinks: false) ==
            FileSystemEntityType.file) {
          found.add(candidate);
        }
      }
    }

    await look(root);
    // icons/<theme>/<size>/<context>/<name>.<extension>
    for (final theme in await _directories(root)) {
      for (final size in await _directories(theme)) {
        for (final context in await _directories(size)) {
          await look(context);
        }
      }
    }
    return found;
  }

  /// Whether another of the user's desktop entries names [icon].
  Future<bool> _sharedIcon(String icon, String desktopPath) async {
    for (final entry in await _entries(_applications)) {
      if (p.equals(entry, desktopPath)) continue;
      try {
        final lines = await File(entry).readAsLines();
        if (lines.any((line) => line.trim() == 'Icon=$icon')) return true;
      } on FileSystemException {
        continue;
      } on FormatException {
        continue;
      }
    }
    return false;
  }

  static Future<List<String>> _directories(String path) async {
    try {
      return [
        await for (final entity in Directory(path).list(followLinks: false))
          if (entity is Directory) entity.path,
      ];
    } on FileSystemException {
      return const [];
    }
  }

  static Future<List<String>> _entries(String path) async {
    try {
      return [
        await for (final entity in Directory(path).list(recursive: true))
          if (entity is File && entity.path.endsWith('.desktop')) entity.path,
      ];
    } on FileSystemException {
      return const [];
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // The info file without its file is ignored by trash readers.
    }
  }
}
