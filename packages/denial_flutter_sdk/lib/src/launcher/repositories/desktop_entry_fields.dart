part of 'desktop_apps_repository.dart';

Map<String, String> _parseDesktopEntryLines(Iterable<String> lines) {
  final fields = <String, String>{};
  var inDesktopEntry = false;
  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) {
      continue;
    }
    if (line.startsWith('[') && line.endsWith(']')) {
      inDesktopEntry = line == '[Desktop Entry]';
      continue;
    }
    if (!inDesktopEntry) {
      continue;
    }
    final equals = line.indexOf('=');
    if (equals <= 0) {
      continue;
    }
    fields[line.substring(0, equals)] = line.substring(equals + 1);
  }
  return fields;
}

Map<String, String> _readDesktopEntryFields(File file) {
  return _parseDesktopEntryLines(file.readAsLinesSync());
}

bool _desktopEntryMatchesAppName(
  Map<String, String> fields, {
  required String file,
  required String directory,
  required String requestedName,
}) {
  final relative = p.relative(file, from: directory);
  final desktopFileId = p.split(relative).join('-');
  final identities = <String>[
    desktopFileId.substring(0, desktopFileId.length - '.desktop'.length),
    fields['Name'] ?? '',
    fields['GenericName'] ?? '',
    fields['StartupWMClass'] ?? '',
    fields['X-GNOME-FullName'] ?? '',
    for (final entry in fields.entries)
      if (entry.key.startsWith('Name[')) entry.value,
  ];
  for (final identity in identities) {
    final normalized = _normalizedDesktopIdentity(identity);
    if (normalized == requestedName ||
        (requestedName.length >= 4 && normalized.endsWith(requestedName)) ||
        (normalized.length >= 4 && requestedName.endsWith(normalized))) {
      return true;
    }
  }
  return false;
}

String _normalizedDesktopIdentity(String value) {
  return value.toLowerCase().replaceAll(_desktopIdentityNoise, '');
}

final RegExp _desktopIdentityNoise = RegExp('[^a-z0-9]');

bool _desktopBool(String? value) {
  return value != null && value.toLowerCase() == 'true';
}

Set<String> _desktopList(String? value) {
  if (value == null || value.isEmpty) {
    return const {};
  }
  return value
      .split(';')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toSet();
}

List<String> _desktopStringList(String? value) {
  if (value == null || value.isEmpty) {
    return const <String>[];
  }

  final values = <String>[];
  var current = StringBuffer();

  void addCurrent() {
    final item = current.toString().trim();
    if (item.isNotEmpty) {
      values.add(item);
    }
    current = StringBuffer();
  }

  for (var index = 0; index < value.length; index += 1) {
    final character = value[index];
    if (character == ';') {
      addCurrent();
      continue;
    }
    if (character != r'\' || index + 1 >= value.length) {
      current.write(character);
      continue;
    }

    final escaped = value[++index];
    current.write(switch (escaped) {
      's' => ' ',
      'n' => '\n',
      't' => '\t',
      'r' => '\r',
      r'\' => r'\',
      ';' => ';',
      _ => '${r'\'}$escaped',
    });
  }
  addCurrent();
  return List<String>.unmodifiable(values);
}

String _unescapeDesktopValue(String value) {
  return value
      .replaceAll(r'\s', ' ')
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\t', '\t')
      .replaceAll(r'\\', r'\');
}
