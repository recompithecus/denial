part of 'desktop_apps_repository.dart';

/// Reads [app]'s shortcuts and installer from its desktop entry: the
/// `Actions` key of `[Desktop Entry]` names the `[Desktop Action <id>]`
/// groups to show, in its order. An action without a name or a command is
/// left out, as is one the entry does not list.
Future<DesktopAppDetails> _readDesktopAppDetails(
  DesktopAppsRepository repository,
  DesktopApp app,
) async {
  final List<String> lines;
  try {
    lines = await File(app.desktopPath).readAsLines();
  } on FileSystemException {
    return DesktopAppDetails.none;
  } on FormatException {
    return DesktopAppDetails.none;
  }
  final groups = _parseDesktopEntryGroups(lines);
  final entry = groups['Desktop Entry'] ?? const <String, String>{};
  final plan = _IconSearchPlan(repository._paths);
  final actions = <DesktopAppAction>[];
  for (final id in _desktopStringList(entry['Actions']).toSet()) {
    final fields = groups['Desktop Action $id'];
    if (fields == null) continue;
    final name = repository._localizedDesktopValue(fields, 'Name')?.trim();
    final exec = fields['Exec']?.trim();
    if (name == null || name.isEmpty || exec == null || exec.isEmpty) {
      continue;
    }
    final icon = fields['Icon']?.trim();
    actions.add(
      DesktopAppAction(
        id: id,
        name: _unescapeDesktopValue(name),
        exec: exec,
        iconPath: icon == null || icon.isEmpty
            ? null
            : repository._resolveIconPath(icon, plan: plan),
      ),
    );
  }
  return DesktopAppDetails(
    actions: List.unmodifiable(actions),
    installer:
        _installerOf(entry, app.desktopPath, repository._paths) ??
        await appImageInstallerOf(
          argv: const DesktopExecParser().parse(app.exec, app),
          desktopPath: app.desktopPath,
          icon: entry['Icon']?.trim(),
          homepage: _homepageOf(entry),
          paths: repository._paths,
        ),
  );
}

/// No key for an app's website is standard; these are the ones AppImage
/// tools write. `URL` belongs to link entries, which some tools reuse.
String? _homepageOf(Map<String, String> entry) {
  for (final key in const ['X-AppImage-Homepage', 'X-AppImage-URL', 'URL']) {
    final value = entry[key]?.trim();
    final uri = value == null ? null : Uri.tryParse(value);
    if (uri != null && (uri.isScheme('https') || uri.isScheme('http'))) {
      return value;
    }
  }
  return null;
}

/// Every group of a desktop entry by its name, without the brackets.
Map<String, Map<String, String>> _parseDesktopEntryGroups(
  Iterable<String> lines,
) {
  final groups = <String, Map<String, String>>{};
  Map<String, String>? group;
  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      // A repeated group adds to the first, as [Desktop Entry] does.
      group = groups.putIfAbsent(line.substring(1, line.length - 1), () => {});
      continue;
    }
    final equals = line.indexOf('=');
    if (group == null || equals <= 0) continue;
    group[line.substring(0, equals).trim()] = line.substring(equals + 1).trim();
  }
  return groups;
}

/// Flatpak marks the entries it exports with `X-Flatpak`, Droidloom with
/// `X-Droidloom-Package`. An AppImage is known by the file its command
/// runs ([appImageInstallerOf]); every other app has no installer.
DesktopAppInstaller? _installerOf(
  Map<String, String> entry,
  String desktopPath,
  RuntimePaths paths,
) {
  final package = entry['X-Droidloom-Package']?.trim();
  if (package != null && package.isNotEmpty) {
    return DroidloomInstaller(
      package,
      androidUser: int.tryParse(entry['X-Droidloom-User'] ?? '') ?? 0,
    );
  }
  final flatpak = entry['X-Flatpak']?.trim();
  if (flatpak != null && flatpak.isNotEmpty) {
    final userInstallation = p.join(
      paths.homeDir,
      '.local',
      'share',
      'flatpak',
    );
    return FlatpakInstaller(
      flatpak,
      systemWide: !p.isWithin(userInstallation, desktopPath),
    );
  }
  return null;
}
