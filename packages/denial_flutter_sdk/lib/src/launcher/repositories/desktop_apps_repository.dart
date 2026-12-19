import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../runtime_paths.dart';
import '../models/desktop_app.dart';
import '../models/desktop_app_details.dart';
import '../services/appimage_file.dart';
import '../services/desktop_exec_parser.dart';

part 'desktop_app_details_reader.dart';
part 'desktop_entry_fields.dart';
part 'desktop_icon_search.dart';

class DesktopAppsRepository {
  const DesktopAppsRepository({required this._paths});

  final RuntimePaths _paths;

  /// Watches the XDG application directories for desktop-entry changes.
  ///
  /// Filesystem watching is best effort. A directory which does not exist yet
  /// is watched for through its nearest existing ancestor; one which cannot
  /// be watched is skipped, while the launcher's slower polling path remains
  /// available as a fallback.
  Future<DesktopAppsWatcher> watchApplications({
    required void Function() onChanged,
  }) async {
    final subscriptions = <StreamSubscription<FileSystemEvent>>[];
    final watcher = DesktopAppsWatcher._(subscriptions);
    // Directories that may appear later, as ~/.local/share/applications does
    // when Droidloom first exports its apps, by their nearest existing
    // ancestor.
    final missing = <String, List<String>>{};
    for (final directory in _paths.desktopApplicationDirs()) {
      try {
        if (!await directory.exists()) {
          final ancestor = await _nearestExistingAncestor(directory.path);
          if (ancestor == null) {
            watcher._complete = false;
          } else {
            missing.putIfAbsent(ancestor, () => []).add(directory.path);
          }
          continue;
        }
        subscriptions.add(
          directory.watch().listen(
            (event) {
              if (_isDesktopApplicationEvent(event)) {
                onChanged();
              }
            },
            onError: (_) {
              // A periodic rescan remains active if a mount or directory stops
              // supporting filesystem notifications during the session.
              watcher._complete = false;
            },
          ),
        );
      } on Object {
        // Some system and sandboxed application directories may be
        // inaccessible. Discovery still covers every readable directory.
        watcher._complete = false;
      }
    }
    for (final MapEntry(key: ancestor, value: directories) in missing.entries) {
      try {
        subscriptions.add(
          Directory(ancestor)
              .watch(events: FileSystemEvent.create | FileSystemEvent.move)
              .listen(
                (event) {
                  final created = event is FileSystemMoveEvent
                      ? event.destination ?? event.path
                      : event.path;
                  if (directories.any(
                    (dir) => p.equals(created, dir) || p.isWithin(created, dir),
                  )) {
                    // Nothing watches inside the new directory; the
                    // launcher's rescans cover it from now on.
                    watcher._complete = false;
                    onChanged();
                  }
                },
                onError: (_) {
                  watcher._complete = false;
                },
              ),
        );
      } on Object {
        watcher._complete = false;
      }
    }
    return watcher;
  }

  Future<List<DesktopApp>> loadApplications() async {
    final filesById = <String, File>{};
    for (final dir in _paths.desktopApplicationDirs()) {
      try {
        if (!await dir.exists()) {
          continue;
        }

        await for (final entity in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (!entity.path.endsWith('.desktop')) {
            continue;
          }
          // Directory listings already identify regular files. Only symlinks
          // need another filesystem lookup to resolve their target type.
          if (entity is! File &&
              (entity is! Link ||
                  await FileSystemEntity.type(entity.path) !=
                      FileSystemEntityType.file)) {
            continue;
          }

          final relative = p.relative(entity.path, from: dir.path);
          final desktopFileId = p.split(relative).join('-');
          filesById.putIfAbsent(desktopFileId, () => File(entity.path));
        }
      } on FileSystemException {
        // Keep entries already discovered if a directory disappears or an
        // inaccessible subtree interrupts enumeration, then try the next root.
      }
    }

    final iconCache = <String, String?>{};
    final iconSearchPlan = _IconSearchPlan(_paths);
    final apps = <DesktopApp>[];
    for (final entry in filesById.entries) {
      try {
        final app = await _parseDesktopFile(
          entry.key,
          entry.value,
          iconCache,
          iconSearchPlan,
        );
        if (app != null) {
          apps.add(app);
        }
      } on FileSystemException {
        // Package installation/removal can race with the directory scan.
      } on FormatException {
        // One desktop entry with invalid text must not hide the other apps.
      }
    }

    apps.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      if (byName != 0) {
        return byName;
      }
      return a.id.compareTo(b.id);
    });
    return apps;
  }

  /// The application a desktop file ID names, such as a notification's
  /// `desktop-entry` hint; the `.desktop` suffix is optional.
  Future<DesktopApp?> loadApplication(String desktopEntry) async {
    final entry = desktopEntry.trim();
    if (entry.isEmpty ||
        entry.contains('/') ||
        entry.contains(r'\') ||
        entry == '.' ||
        entry == '..') {
      return null;
    }
    final id = entry.endsWith('.desktop') ? entry : '$entry.desktop';
    for (final directory in _paths.desktopApplicationDirs()) {
      final file = File(p.join(directory.path, id));
      try {
        if (await file.exists()) {
          return await _parseDesktopFile(
            id,
            file,
            <String, String?>{},
            _IconSearchPlan(_paths),
          );
        }
      } on FileSystemException {
        // A directory that disappears does not hide the next one.
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  /// [app]'s shortcuts and installer, read from its desktop entry now.
  Future<DesktopAppDetails> loadDetails(DesktopApp app) =>
      _readDesktopAppDetails(this, app);

  Future<DesktopApp?> _parseDesktopFile(
    String id,
    File file,
    Map<String, String?> iconCache,
    _IconSearchPlan iconSearchPlan,
  ) async {
    final fields = _parseDesktopEntryLines(await file.readAsLines());

    if ((fields['Type'] ?? 'Application') != 'Application') {
      return null;
    }
    if (_desktopBool(fields['Hidden']) || _desktopBool(fields['NoDisplay'])) {
      return null;
    }
    if (_desktopBool(fields['Terminal'])) {
      return null;
    }
    if (!_matchesCurrentDesktop(fields)) {
      return null;
    }

    final tryExec = fields['TryExec'];
    if (tryExec != null && tryExec.isNotEmpty && !_binaryAvailable(tryExec)) {
      return null;
    }

    final name = _localizedDesktopValue(fields, 'Name');
    final exec = fields['Exec'];
    if (name == null || name.trim().isEmpty || exec == null || exec.isEmpty) {
      return null;
    }

    final icon = fields['Icon']?.trim();
    final iconPath = icon == null || icon.isEmpty
        ? null
        : iconCache.putIfAbsent(
            icon,
            () => _resolveIconPath(icon, plan: iconSearchPlan),
          );
    final categories = (fields['Categories'] ?? '')
        .split(';')
        .map((category) => category.trim())
        .where((category) => category.isNotEmpty)
        .toList(growable: false);
    final keywords = _desktopStringList(
      _localizedDesktopValue(fields, 'Keywords'),
    );

    return DesktopApp(
      id: id,
      name: _unescapeDesktopValue(name.trim()),
      exec: exec,
      desktopPath: file.path,
      categories: categories,
      keywords: keywords,
      icon: icon,
      iconPath: iconPath,
      startupWmClass: fields['StartupWMClass']?.trim(),
      genericName: _genericName(fields),
    );
  }

  String? _genericName(Map<String, String> fields) {
    final value = _localizedDesktopValue(fields, 'GenericName')?.trim();
    return value == null || value.isEmpty ? null : _unescapeDesktopValue(value);
  }

  String? _localizedDesktopValue(Map<String, String> fields, String key) {
    final locale = _paths.environment['LANG'] ?? '';
    final localeBase = locale.split('.').first;
    final language = localeBase.split('_').first;
    return fields['$key[$localeBase]'] ??
        fields['$key[$language]'] ??
        fields[key];
  }

  bool _matchesCurrentDesktop(Map<String, String> fields) {
    final current = (_paths.environment['XDG_CURRENT_DESKTOP'] ?? 'Denial')
        .split(':')
        .where((item) => item.isNotEmpty)
        .toSet();
    if (current.isEmpty) {
      current.add('Denial');
    }

    final onlyShowIn = _desktopList(fields['OnlyShowIn']);
    if (onlyShowIn.isNotEmpty && onlyShowIn.intersection(current).isEmpty) {
      return false;
    }

    final notShowIn = _desktopList(fields['NotShowIn']);
    if (notShowIn.intersection(current).isNotEmpty) {
      return false;
    }

    return true;
  }

  bool _binaryAvailable(String command) {
    final trimmed = command.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (p.isAbsolute(trimmed)) {
      return File(trimmed).existsSync();
    }

    final path =
        _paths.environment['PATH'] ??
        '/usr/local/sbin:/usr/local/bin:/usr/bin:/bin';
    for (final dir in path.split(':')) {
      if (dir.isEmpty) {
        continue;
      }
      if (File(p.join(dir, trimmed)).existsSync()) {
        return true;
      }
    }
    return false;
  }

  /// Resolves a freedesktop icon name, absolute image path, or file URI.
  ///
  /// Callers displaying external events should run this filesystem search off
  /// the UI isolate and cache its result.
  String? resolveIconPath(String icon) {
    return _resolveIconPath(icon, plan: _IconSearchPlan(_paths));
  }

  String? _resolveIconPath(String icon, {required _IconSearchPlan plan}) {
    final requested = icon.trim();
    final directPath = _localIconPath(requested);
    if (directPath != null) {
      return _isSafeIconFile(directPath) ? directPath : null;
    }
    final uri = Uri.tryParse(requested);
    if (uri != null && uri.hasScheme) {
      return null;
    }

    final name = _stripSupportedExtension(requested);
    if (name.isEmpty || name.contains('/') || name.contains(r'\')) {
      return null;
    }

    for (final root in plan.roots) {
      final pixmapsPath = root.pixmapsPath;
      if (pixmapsPath != null) {
        final pixmap = _findSafeIconInDirectory(pixmapsPath, name);
        if (pixmap != null) {
          return pixmap;
        }
      }

      for (final theme in root.themes) {
        for (final directory in theme.existingDirectories) {
          final path = _findSafeIconInDirectory(directory, name);
          if (path != null) {
            return path;
          }
        }
      }
    }

    return null;
  }

  String? resolveTrayIcon({
    required String iconName,
    required String iconThemePath,
  }) {
    final requested = iconName.trim();
    if (requested.isEmpty) {
      return null;
    }
    final name = _stripSupportedExtension(requested);
    for (final root in RuntimePaths.uniquePaths(iconThemePath.split(':'))) {
      if (!p.isAbsolute(root) || !Directory(root).existsSync()) {
        continue;
      }
      final direct = _findSafeIconInDirectory(root, name);
      if (direct != null) {
        return direct;
      }
      for (final size in _trayIconSizes) {
        final sizeDir = p.join(root, size);
        if (!Directory(sizeDir).existsSync()) {
          continue;
        }
        for (final context in _trayIconContexts) {
          final contextDir = p.join(sizeDir, context);
          if (!Directory(contextDir).existsSync()) {
            continue;
          }
          final candidate = _findSafeIconInDirectory(contextDir, name);
          if (candidate != null) {
            return candidate;
          }
        }
      }
    }
    return resolveIconPath(requested);
  }

  String? resolveNotificationIcon({
    required String appIcon,
    required String desktopEntry,
    required String appName,
  }) {
    final iconSearchPlan = _IconSearchPlan(_paths);
    final iconCache = <String, String?>{};
    String? resolveCachedIcon(String icon) {
      return iconCache.putIfAbsent(
        icon,
        () => _resolveIconPath(icon, plan: iconSearchPlan),
      );
    }

    final trimmedAppIcon = appIcon.trim();
    if (trimmedAppIcon.isNotEmpty) {
      final direct = resolveCachedIcon(trimmedAppIcon);
      if (direct != null) {
        return direct;
      }
    }

    final desktopIcon = _resolveDesktopEntryIcon(
      desktopEntry,
      resolveIcon: resolveCachedIcon,
    );
    if (desktopIcon != null) {
      return desktopIcon;
    }

    final requestedName = _normalizedDesktopIdentity(appName);
    if (requestedName.isEmpty) {
      return null;
    }

    for (final directory in _paths.desktopApplicationDirs()) {
      try {
        if (!directory.existsSync()) {
          continue;
        }
        for (final entity in directory.listSync(
          recursive: true,
          followLinks: false,
        )) {
          if (!entity.path.endsWith('.desktop') ||
              FileSystemEntity.typeSync(entity.path, followLinks: true) !=
                  FileSystemEntityType.file) {
            continue;
          }
          final fields = _readDesktopEntryFields(File(entity.path));
          if (!_desktopEntryMatchesAppName(
            fields,
            file: entity.path,
            directory: directory.path,
            requestedName: requestedName,
          )) {
            continue;
          }
          final icon = fields['Icon']?.trim() ?? '';
          if (icon.isNotEmpty) {
            final resolved = resolveCachedIcon(icon);
            if (resolved != null) {
              return resolved;
            }
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }

  String? _resolveDesktopEntryIcon(
    String desktopEntry, {
    required String? Function(String icon) resolveIcon,
  }) {
    final requestedEntry = desktopEntry.trim();
    if (requestedEntry.isEmpty ||
        requestedEntry.contains('/') ||
        requestedEntry.contains(r'\') ||
        requestedEntry == '.' ||
        requestedEntry == '..') {
      return null;
    }
    final normalizedEntry = requestedEntry.endsWith('.desktop')
        ? requestedEntry
        : '$requestedEntry.desktop';

    for (final directory in _paths.desktopApplicationDirs()) {
      try {
        final direct = File(p.join(directory.path, normalizedEntry));
        if (direct.existsSync()) {
          final icon = _readDesktopEntryFields(direct)['Icon']?.trim() ?? '';
          if (icon.isNotEmpty) {
            final resolved = resolveIcon(icon);
            if (resolved != null) {
              return resolved;
            }
          }
        }
        if (!directory.existsSync()) {
          continue;
        }
        for (final entity in directory.listSync(
          recursive: true,
          followLinks: false,
        )) {
          if (!entity.path.endsWith('.desktop') ||
              FileSystemEntity.typeSync(entity.path, followLinks: true) !=
                  FileSystemEntityType.file) {
            continue;
          }
          final relative = p.relative(entity.path, from: directory.path);
          final desktopFileId = p.split(relative).join('-');
          if (desktopFileId != normalizedEntry) {
            continue;
          }
          final icon =
              _readDesktopEntryFields(File(entity.path))['Icon']?.trim() ?? '';
          if (icon.isNotEmpty) {
            final resolved = resolveIcon(icon);
            if (resolved != null) {
              return resolved;
            }
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }
}

Future<String?> _nearestExistingAncestor(String path) async {
  var current = p.dirname(path);
  while (!await Directory(current).exists()) {
    final parent = p.dirname(current);
    if (parent == current) {
      return null;
    }
    current = parent;
  }
  return current;
}

class DesktopAppsWatcher {
  DesktopAppsWatcher._(this._subscriptions);

  final List<StreamSubscription<FileSystemEvent>> _subscriptions;
  bool _disposed = false;
  bool _complete = true;

  /// Every existing application directory is watched, none has failed and
  /// none of the missing ones has appeared. Changes below a subdirectory or
  /// in a directory created later still need the launcher's periodic rescan.
  bool get complete => _complete && !_disposed;

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await Future.wait(
      _subscriptions.map((subscription) => subscription.cancel()),
    );
  }
}

bool _isDesktopApplicationEvent(FileSystemEvent event) {
  if (event.path.endsWith('.desktop')) {
    return true;
  }
  return event is FileSystemMoveEvent &&
      (event.destination?.endsWith('.desktop') ?? false);
}
