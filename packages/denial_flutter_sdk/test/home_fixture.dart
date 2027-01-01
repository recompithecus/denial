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

  Future<void> uninstall(List<String> apps) async {
    for (final id in apps) {
      await File(p.join(dir.path, 'system', 'applications', '$id.desktop'))
          .delete();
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
  addTearDown(() async {
    // A save the controller did not await may still be writing.
    for (var i = 0; ; i += 1) {
      try {
        await dir.delete(recursive: true);
        return;
      } on FileSystemException {
        if (i >= 10) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });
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

/// The saved layout once [done] holds for it, or the last one read.
Future<Map<String, Object?>> savedWhen(
  TestHome home,
  bool Function(Map<String, Object?> saved) done,
) async {
  var saved = const <String, Object?>{};
  for (var i = 0; i < 50; i += 1) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    try {
      final text = await home.layout.readAsString();
      if (!text.endsWith('\n')) continue;
      saved = jsonDecode(text) as Map<String, Object?>;
      if (done(saved)) break;
    } on FormatException {
      continue;
    }
  }
  return saved;
}
