// A temporary home for the home grid controller's tests.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// A home directory with desktop entries for [apps] and, when given, a
/// saved home layout.
class TestHome {
  TestHome(this.dir);

  final Directory dir;

  RuntimePaths get paths => RuntimePaths(
    environment: {
      'HOME': dir.path,
      'XDG_DATA_DIRS': p.join(dir.path, 'system'),
    },
  );

  File get layout =>
      File(p.join(dir.path, '.config', 'denia-home', 'layout.json'));

  Future<void> install(List<String> apps) async {
    final applications = Directory(p.join(dir.path, 'system', 'applications'));
    await applications.create(recursive: true);
    for (final id in apps) {
      await File(p.join(applications.path, '$id.desktop')).writeAsString(
        '[Desktop Entry]\nType=Application\nName=$id\nExec=$id\n',
      );
    }
  }

  Future<void> save(Map<String, Object?> layout) async {
    await this.layout.parent.create(recursive: true);
    await this.layout.writeAsString(jsonEncode(layout));
  }

  /// A fresh start of home: a new container reads the files again.
  Future<(ProviderContainer, HomeGridState)> start() async {
    final container = ProviderContainer(
      overrides: [runtimePathsProvider.overrideWithValue(paths)],
    );
    addTearDown(container.dispose);
    final state = await container.read(homeGridControllerProvider.future);
    return (container, state);
  }
}

Future<TestHome> testHome() async {
  final dir = await Directory.systemTemp.createTemp('home-grid');
  addTearDown(() => dir.delete(recursive: true));
  return TestHome(dir);
}

List<String?> slotIds(HomeGridState state) => [
  for (final item in state.slots) item?.id,
];

Future<Map<String, Object?>> savedLayout(TestHome home) async {
  // Saving is not awaited by the controller; give it a moment.
  for (var i = 0; i < 50; i += 1) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (await home.layout.exists()) {
      final text = await home.layout.readAsString();
      if (text.endsWith('\n')) {
        return jsonDecode(text) as Map<String, Object?>;
      }
    }
  }
  throw StateError('layout.json was not written');
}

