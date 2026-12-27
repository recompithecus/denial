import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_desktop/src/launcher/photos/photo_search_providers.dart';
import 'package:denial_desktop/src/launcher/widgets/home_app_drawer.dart';
import 'package:denial_desktop/src/launcher/widgets/home_drawer_recent.dart';
import 'package:denial_desktop/src/state/osk_shape.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// An in-memory photo index service.
class FakePhotoService implements PhotoSearchService {
  Duration latency = const Duration(milliseconds: 4);
  final Map<String, PhotoAnswer> answers = {};
  final List<String> asked = [];
  PhotoIndexState index = const PhotoIndexState(
    done: 4,
    total: 4,
    textPending: 0,
    charging: false,
  );
  final _changed = StreamController<void>.broadcast();

  @override
  Future<PhotoAnswer> search(String text, int limit) async {
    asked.add('search:$text');
    await Future<void>.delayed(latency);
    return answers[text] ?? const PhotoAnswer(PhotoSearchStatus.ok, []);
  }

  @override
  Future<PhotoAnswer> similar(String path, int limit) async {
    asked.add('similar:$path');
    await Future<void>.delayed(latency);
    return answers['similar:$path'] ??
        const PhotoAnswer(PhotoSearchStatus.ok, []);
  }

  @override
  Future<PhotoIndexState> state() async => index;

  @override
  Stream<void> get changed => _changed.stream;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> close() async {}
}

const OskShape _shape = (split: false, height: 1.0);

/// The shell with the keyboard down, or up for the drawer's field and drawn
/// [keyboard] tall.
class _Shell extends ReferenceShellController {
  _Shell({required this.keyboard, required this.locked});

  final double keyboard;
  final bool locked;

  @override
  ReferenceShellState build() {
    reportEdgePanelExtent(keyboard);
    return ReferenceShellState.initial(
      ShellState(windows: const [], windowSnapshotSequence: 0, locked: locked),
    ).copyWith(
      edgePanelVisible: keyboard > 0,
      keyboardFieldRides: keyboard > 0,
    );
  }
}

class _Grid extends HomeGridController {
  _Grid({required this.showLabels});

  final bool showLabels;

  @override
  Future<HomeGridState> build() async =>
      HomeGridState(slots: const [], drawer: true, showLabels: showLabels);
}

class _Recents implements ApplicationRecentsStore {
  @override
  Future<List<String>> readEntries() async => const [];

  @override
  Future<void> saveEntries(List<String> entries) async {}
}

HomeGridItem drawerApp(String name) => HomeGridItem.app(
  DesktopApp(
    id: '$name.desktop',
    name: name,
    exec: name,
    desktopPath: '/x/$name.desktop',
    categories: const [],
  ),
);

/// Photos on disk for a test: small PNGs, so tiles and previews decode.
class PhotoFolder {
  PhotoFolder._(this.dir);

  static Future<PhotoFolder> make(WidgetTester tester) async {
    final dir = Directory.systemTemp.createTempSync('drawer-photos');
    addTearDown(() => dir.deleteSync(recursive: true));
    final folder = PhotoFolder._(dir);
    folder._png = (await tester.runAsync(() => _picture(64, 48)))!;
    return folder;
  }

  final Directory dir;
  late Uint8List _png;

  String get cache => '${dir.path}/cache';

  /// The path of a copy of [source] named [name].
  String copy(String name, String source) {
    final path = '${dir.path}/Pictures/$name.jpg';
    File(path).parent.createSync(recursive: true);
    File(source).copySync(path);
    return path;
  }

  /// The path of a photo named [name], written now.
  String photo(String name) {
    final path = '${dir.path}/Pictures/$name.png';
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(_png);
    return path;
  }

  static Future<Uint8List> _picture(int width, int height) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..color = const ui.Color(0xff6699cc),
    );
    final image = await recorder.endRecording().toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
}

/// What the drawer did that the shell would see.
class DrawerLog {
  final launched = <String>[];
  final opened = <String>[];
  int closes = 0;
}

const Size phoneUpright = Size(608, 1344);

/// The drawer, open, with [service] as the photo index (null: none
/// installed) and [apps] in it.
Future<DrawerLog> pumpPhotoDrawer(
  WidgetTester tester, {
  FakePhotoService? service,
  required PhotoFolder folder,
  List<String> apps = const ['Files', 'Maps', 'Terminal'],
  Size size = phoneUpright,
  bool keyboard = false,
  bool locked = false,
  bool showLabels = false,
  bool reduceMotion = false,
  double pixelRatio = 2,
  Key? boundary,
  String fontFamily = '',
  Future<OpenWithOutcome> Function(String path)? openWith,
  ShellDesignTokens tokens = asamaDrawer,
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = size * pixelRatio;
  tester.view.devicePixelRatio = pixelRatio;
  addTearDown(tester.view.reset);
  final log = DrawerLog();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        referenceShellProvider.overrideWith(
          () => _Shell(
            keyboard: keyboard
                ? ReferenceShellMetrics.edgePanelHeight(
                    size,
                    shortcuts: false,
                    shape: _shape,
                  )
                : 0,
            locked: locked,
          ),
        ),
        launcherSourcesProvider.overrideWithValue(const []),
        oskShapeProvider.overrideWithValue(_shape),
        homeGridControllerProvider.overrideWith(
          () => _Grid(showLabels: showLabels),
        ),
        applicationRecentsStoreProvider.overrideWithValue(_Recents()),
        homeDrawerHiddenAppsProvider.overrideWith((ref) async => const []),
        photoSearchOpenerProvider.overrideWithValue(() async => service),
        photoThumbnailsProvider.overrideWithValue(
          PhotoThumbnails(cacheHome: folder.cache),
        ),
        photoOpenWithProvider.overrideWithValue(
          openWith ??
              (path) async {
                log.opened.add(path);
                return OpenWithOutcome.opened;
              },
        ),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          devicePixelRatio: pixelRatio,
          disableAnimations: reduceMotion,
        ),
        child: Localizations(
          locale: locale,
          delegates: AppLocalizations.localizationsDelegates,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ShellTheme(
              data: ShellThemeData(
                transparencyMode: ShellTransparencyMode.off,
                panelOpacity: 0.5,
                tokens: tokens,
                fontFamily: fontFamily,
              ),
              child: RepaintBoundary(
                key: boundary,
                child: DefaultTextStyle(
                  style: TextStyle(
                    fontFamily: fontFamily.isEmpty ? null : fontFamily,
                  ),
                  child: HomeAppDrawer(
                    openness: const AlwaysStoppedAnimation<double>(1),
                    slots: [for (final name in apps) drawerApp(name)],
                    offHome: const [],
                    columns: 4,
                    onLaunch: (app, _) => log.launched.add(app.id),
                    onHold: (_, _, _) {},
                    onDrag: (_) {},
                    onDragEnd: (velocity) {
                      if (velocity > 0) log.closes++;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // The service is found, and its State read.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
  await tester.pump();
  return log;
}

/// Types [text] and lets photos answer (the typing pause, then the reply).
Future<void> typeAndWait(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump();
}

/// Lets real file and image work finish, then draws.
Future<void> settleFiles(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

PhotoHit photoHit(
  String path, {
  PhotoHitKind kind = PhotoHitKind.description,
  String word = '',
}) => PhotoHit(path: path, score: 0.3, kind: kind, word: word);

/// The drawer's grid as Simon's design-language theme sets it (asama):
/// icons 60 in columns at most 88 wide, 11 apart, at least five; u = 22.
const asamaDrawer = ShellDesignTokens(
  id: 'asama-drawer',
  space: ShellSpaceScale(touchUnit: 22, pointerUnit: 12),
  home: ShellHomeTokens(
    drawer: ShellDrawerTokens(
      icon: 60,
      tileMaxWidth: 88,
      minColumns: 5,
      columnGap: 11,
      label: TextStyle(
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        decoration: TextDecoration.none,
      ),
    ),
  ),
);
