import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_test/flutter_test.dart';

Future<(HomeLayoutRepository, File)> _repository() async {
  final home = await Directory.systemTemp.createTemp('home-drawer-options');
  addTearDown(() => home.delete(recursive: true));
  final paths = RuntimePaths(environment: {'HOME': home.path});
  return (HomeLayoutRepository(paths: paths), await paths.layoutFile());
}

void main() {
  test('a layout without the drawer options keeps the keyboard for a tap '
      'and shows names', () async {
    final (repository, file) = await _repository();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode({'version': 6, 'drawer': true}));

    final saved = await repository.readSavedLayouts();

    expect(saved.keyboardOnOpen, isFalse);
    expect(saved.showLabels, isTrue);
  });

  test('the drawer options are read and written beside the drawer', () async {
    final (repository, file) = await _repository();
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'version': 6,
        'drawer': true,
        'keyboardOnOpen': true,
        'showLabels': false,
      }),
    );

    final saved = await repository.readSavedLayouts();
    expect(saved.keyboardOnOpen, isTrue);
    expect(saved.showLabels, isFalse);

    await repository.saveLayouts(saved);
    final written = jsonDecode(await file.readAsString()) as Map;
    expect(written['keyboardOnOpen'], isTrue);
    expect(written['showLabels'], isFalse);
  });

  test('the defaults are not written', () async {
    final (repository, file) = await _repository();
    await repository.saveLayouts(const HomeSavedLayouts(drawer: true));
    final written = jsonDecode(await file.readAsString()) as Map;
    expect(written.containsKey('keyboardOnOpen'), isFalse);
    expect(written.containsKey('showLabels'), isFalse);
  });
}
