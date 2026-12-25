// Writes the shell's themes as JSON for the UI sheet (tools/ui-sheet). Runs
// only when UI_SHEET_OUT names a directory; a plain `flutter test` skips it.
import 'dart:convert';
import 'dart:io';

import 'package:denial_desktop/src/launcher/app_menu_style.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contributed_themes.dart';
import 'surface_json.dart';
import 'token_json.dart';
import 'user_layer.dart';

final String? _out = Platform.environment['UI_SHEET_OUT'];

/// The colours whose accents the sheet lists: the user's own, then the
/// presets Settings offers (UI_SHEET_ACCENTS, written by the apps' export).
List<(String, Color)> _chosen() {
  final chosen = <(String, Color)>[('Your accent', userAccent)];
  final path = Platform.environment['UI_SHEET_ACCENTS'];
  if (path == null || !File(path).existsSync()) return chosen;
  // The apps' export, whose `presets` are Settings' ACCENTS.
  final json = jsonDecode(File(path).readAsStringSync());
  final presets = (json is Map ? json['presets'] : json) as List<dynamic>;
  for (final preset in presets.cast<Map<String, dynamic>>()) {
    final argb = int.parse((preset['argb'] as String).substring(1), radix: 16);
    chosen.add((preset['name'] as String, Color(argb)));
  }
  return chosen;
}

void main() {
  test('exports every theme in the catalog', () {
    final catalog = ShellThemeCatalog(
      contributedThemes.map((theme) => theme.tokens),
    );
    final chosen = _chosen();
    final json = {
      'themes': [
        for (final id in catalog.ids)
          {
            ...themeJson(catalog.resolve(id), chosen),
            'surfaces': surfacesJson(catalog.resolve(id)),
          },
      ],
      'curves': curves(),
      // The shell's own values no theme token holds yet, read from the
      // widgets that draw them, so the sheet never keeps a copy.
      'shell': {'destructive': hex(AppMenuStyle.destructive)},
      'user': userLayerJson,
    };
    final file = File('$_out/shell-tokens.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(json));
    expect(file.existsSync(), isTrue);
    expect(catalog.ids.length, contributedThemes.length + 1);
  }, skip: _out == null ? 'UI_SHEET_OUT is not set' : false);
}
