part of 'desktop_apps_repository.dart';

const List<String> _iconExtensions = <String>[
  'png',
  'webp',
  'jpg',
  'jpeg',
  'svg',
];

const List<String> _supportedIconExtensions = <String>[
  '.png',
  '.webp',
  '.jpg',
  '.jpeg',
  '.svg',
];

const List<String> _preferredIconThemeNames = <String>[
  'hicolor',
  'Adwaita',
  'Tela',
];

const List<String> _trayIconSizes = <String>[
  'scalable',
  '128x128',
  '96x96',
  '64x64',
  '48x48',
  '32x32',
  '24x24',
  '22x22',
  '16x16',
];

const List<String> _trayIconContexts = <String>[
  'status',
  'apps',
  'devices',
  'actions',
];

const List<String> _preferredIconSizes = <String>[
  'scalable',
  '512x512',
  '256x256',
  '192x192',
  '128x128',
  '96x96',
  '64x64',
  '48x48',
  '36x36',
  '32x32',
  '24x24',
  '22x22',
  '16x16',
];

const List<String> _preferredIconContexts = <String>[
  'apps',
  'status',
  'actions',
  'devices',
  'categories',
  'places',
  'mimetypes',
  'legacy',
  'panel',
  'ui',
];

final List<String> _conventionalIconThemeDirectories =
    List<String>.unmodifiable(<String>[
      for (final size in _preferredIconSizes)
        for (final context in _preferredIconContexts) p.join(size, context),
      for (final context in _preferredIconContexts) p.join('symbolic', context),
    ]);

final Set<String> _conventionalIconThemeDirectorySet = Set<String>.unmodifiable(
  _conventionalIconThemeDirectories,
);

/// Ephemeral, lazily populated per-call cache of existing icon directories.
///
/// Roots are traversed strictly root-first (each root's `pixmaps/` followed by
/// its `icons/` themes before moving to the next root) so higher-priority roots
/// such as `~/.local/share/icons` are never shadowed by `/usr/share/pixmaps`.
final class _IconSearchPlan {
  _IconSearchPlan(this._paths);

  final RuntimePaths _paths;
  List<_IconRootSearchPlan>? _roots;

  List<_IconRootSearchPlan> get roots => _roots ??= _paths
      .iconRoots()
      .map(_IconRootSearchPlan.new)
      .toList(growable: false);
}

final class _IconRootSearchPlan {
  _IconRootSearchPlan(this.root);

  final String root;
  bool _pixmapsChecked = false;
  String? _pixmapsPath;
  bool _iconsChecked = false;
  String? _iconsPath;
  List<_IconThemeSearchPlan>? _preferredThemes;
  List<_IconThemeSearchPlan>? _discoveredThemes;

  String? get pixmapsPath {
    if (!_pixmapsChecked) {
      _pixmapsChecked = true;
      final candidate = p.join(root, 'pixmaps');
      if (Directory(candidate).existsSync()) {
        _pixmapsPath = candidate;
      }
    }
    return _pixmapsPath;
  }

  Iterable<_IconThemeSearchPlan> get themes sync* {
    if (!_iconsChecked) {
      _iconsChecked = true;
      final candidate = p.join(root, 'icons');
      if (Directory(candidate).existsSync()) {
        _iconsPath = candidate;
      }
    }
    final iconsPath = _iconsPath;
    if (iconsPath == null) {
      return;
    }

    final preferred = _preferredThemes ??= <_IconThemeSearchPlan>[
      for (final name in _preferredIconThemeNames)
        _IconThemeSearchPlan(p.join(iconsPath, name)),
    ];
    for (final theme in preferred) {
      if (theme.exists) {
        yield theme;
      }
    }

    final discovered = _discoveredThemes ??= _discoverThemes(
      iconsPath,
      preferred,
    );
    for (final theme in discovered) {
      if (theme.exists) {
        yield theme;
      }
    }
  }

  static List<_IconThemeSearchPlan> _discoverThemes(
    String iconsPath,
    List<_IconThemeSearchPlan> preferred,
  ) {
    final seen = <String>{for (final theme in preferred) theme.path};
    final discovered = <_IconThemeSearchPlan>[];
    try {
      for (final entity in Directory(iconsPath).listSync(followLinks: false)) {
        if (entity is Directory &&
            entity.path.isNotEmpty &&
            seen.add(entity.path)) {
          discovered.add(_IconThemeSearchPlan(entity.path, knownExists: true));
        }
      }
    } on FileSystemException {
      // Unreadable icon roots contribute no additional discovered themes.
    }
    return discovered;
  }
}

final class _IconThemeSearchPlan {
  _IconThemeSearchPlan(this.path, {bool? knownExists}) : _exists = knownExists;

  final String path;
  bool? _exists;
  final List<String> _existingDirectories = <String>[];
  int _nextConventionalIndex = 0;
  List<String>? _indexDirectories;
  int _nextIndexDirectory = 0;

  bool get exists => _exists ??= Directory(path).existsSync();

  Iterable<String> get existingDirectories sync* {
    if (!exists) {
      return;
    }

    final cachedCount = _existingDirectories.length;
    for (var i = 0; i < cachedCount; i += 1) {
      yield _existingDirectories[i];
    }

    while (_nextConventionalIndex < _conventionalIconThemeDirectories.length) {
      final relative =
          _conventionalIconThemeDirectories[_nextConventionalIndex++];
      final candidate = p.join(path, relative);
      if (Directory(candidate).existsSync()) {
        _existingDirectories.add(candidate);
        yield candidate;
      }
    }

    final indexDirectories = _indexDirectories ??=
        _readExtraIconThemeDirectories(path);
    while (_nextIndexDirectory < indexDirectories.length) {
      final relative = indexDirectories[_nextIndexDirectory++];
      final candidate = p.join(path, relative);
      if (Directory(candidate).existsSync()) {
        _existingDirectories.add(candidate);
        yield candidate;
      }
    }
  }
}

String? _findSafeIconInDirectory(String directory, String name) {
  for (final extension in _iconExtensions) {
    final path = p.join(directory, '$name.$extension');
    if (_isSafeIconFile(path)) {
      return path;
    }
  }
  return null;
}

List<String> _readExtraIconThemeDirectories(String theme) {
  final index = File(p.join(theme, 'index.theme'));
  final seen = <String>{..._conventionalIconThemeDirectorySet};
  final directories = <String>[];
  try {
    var inIconTheme = false;
    for (final rawLine in index.readAsLinesSync()) {
      final line = rawLine.trim();
      if (line.startsWith('[') && line.endsWith(']')) {
        inIconTheme = line == '[Icon Theme]';
        continue;
      }
      if (!inIconTheme) {
        continue;
      }
      final equals = line.indexOf('=');
      if (equals <= 0) {
        continue;
      }
      final key = line.substring(0, equals);
      if (key != 'Directories' && key != 'ScaledDirectories') {
        continue;
      }
      for (final value in line.substring(equals + 1).split(',')) {
        final directory = value.trim();
        if (_isSafeRelativeIconDirectory(directory) && seen.add(directory)) {
          directories.add(directory);
        }
      }
    }
  } on FileSystemException {
    // Themes without an index still get the conventional lookup paths above.
  }
  return directories;
}

bool _isSafeRelativeIconDirectory(String value) {
  if (value.isEmpty || p.isAbsolute(value)) {
    return false;
  }
  return !p
      .split(value)
      .any(
        (component) =>
            component.isEmpty || component == '.' || component == '..',
      );
}

String? _localIconPath(String value) {
  if (p.isAbsolute(value)) {
    return value;
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'file') {
    return null;
  }
  try {
    return uri.toFilePath();
  } on FormatException {
    return null;
  } on UnsupportedError {
    return null;
  }
}

String _stripSupportedExtension(String icon) {
  final lower = icon.toLowerCase();
  for (final extension in _supportedIconExtensions) {
    if (lower.endsWith(extension)) {
      return icon.substring(0, icon.length - extension.length);
    }
  }
  return icon;
}

bool _isSupportedIconPath(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.png') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.svg');
}

bool _isSafeIconFile(String path) {
  if (!_isSupportedIconPath(path)) {
    return false;
  }
  try {
    final stat = File(path).statSync();
    return stat.type == FileSystemEntityType.file &&
        stat.size > 0 &&
        stat.size <= 8 * 1024 * 1024;
  } on FileSystemException {
    return false;
  }
}
