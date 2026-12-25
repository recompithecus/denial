// Mix over a theme file. Each choice of Mix's draws or moves its part once in
// a light and a dark theme from a file, and a choice of the user's is the
// one that counts: a file's motion values do not reach a motion Mix gives.
//
// SECTION names a theme.json to test with; MIX_SHOTS a folder for pictures.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/widgets/notification_banner.dart'
    show TopOverlayLayer;
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme_engine.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:denial_mix/denial_mix.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../plugins/denial_desktop/test/support/desk_scenes.dart';
import '../../../plugins/denial_desktop/test/support/flow_scenes.dart';
import '../../../plugins/denial_desktop/test/support/surface_scenes.dart';

class _Settings extends ShellSettingsController {
  _Settings(this.plugins);
  final Map<String, Object> plugins;
  @override
  ShellSettings build() => ShellSettings.fromJson({'plugins': plugins});
}

class _Battery extends BatteryController {
  @override
  BatteryStatus build() => const BatteryStatus(capacity: 58, charging: false);
}

const _phone = Size(540, 1195);

SurfaceScene _named(String name) =>
    surfaceScenes.firstWhere((scene) => scene.name == name);

/// Where each part shows: a scene and its size.
final _places = <String, ({SurfaceScene scene, Size size})>{
  ShellPieces.appIcon.id: (scene: _named('home'), size: _phone),
  ShellPieces.battery.id: (scene: _named('lock'), size: _phone),
  ShellPieces.lockClock.id: (scene: _named('lock'), size: _phone),
  ShellPieces.levelOverlay.id: deskScenes.firstWhere(
    (place) => place.scene.name == 'level-hud',
  ),
  ShellPieces.mediaSeekBar.id: flowScenes.firstWhere(
    (place) => place.scene.name == 'media',
  ),
  ShellPieces.topOverlay.id: (
    scene: (
      name: 'top',
      overrides: _named('banner').overrides,
      build: (size, props) => const Stack(children: [TopOverlayLayer()]),
      then: (tester, size, props) => tester.pump(const Duration(seconds: 6)),
    ),
    size: _phone,
  ),
};

/// A theme file with motion values no part of Mix has.
ShellDesignTokens _file() {
  if (Platform.environment['SECTION'] case final path?) {
    final parts = ShellThemeFile.parts(File(path).readAsStringSync(), 'f', []);
    return ShellThemeFile.tokens(
      parts.shell,
      'f',
      [],
      surfaces: parts.surfaces,
    );
  }
  return ShellThemeFile.tokens(
    {
      'motion': {'microIn': 700, 'microOut': 700, 'quick': 900, 'settle': 1100},
      'fontFamily': 'JetBrains Mono',
    },
    'f',
    [],
  );
}

typedef _Choice = ({ThemePart part, String id});

/// Every component Mix has for each part, as its settings page lists them.
Future<List<_Choice>> _choices(WidgetTester tester) async {
  late List<SettingsEntry> rows;
  await pumpSurface(
    tester,
    (
      name: 'rows',
      overrides: () => const [],
      build: (size, props) => Builder(
        builder: (context) {
          rows = const Mix().rows(context);
          return const SizedBox();
        },
      ),
      then: null,
    ),
    _phone,
    ShellDesignTokens.denial,
  );
  final parts = <ThemePart>[
    ShellPieces.appIcon,
    ShellPieces.mediaSeekBar,
    ShellPieces.levelOverlay,
    ShellPieces.battery,
    ShellPieces.lockClock,
    ShellMotions.apps,
    ShellMotions.unlock,
    ShellMotions.homeArrival,
  ];
  return [
    for (final row in rows.whereType<SettingsRow>())
      for (final part in parts)
        if (row.option.id == 'denial_mix.${part.id}')
          for (final id in row.choices.keys)
            if (id != 'denial') (part: part, id: id),
  ];
}

void main() {
  final tokens = _file();
  final shots = Platform.environment['MIX_SHOTS'];

  Future<void> show(
    WidgetTester tester,
    ({SurfaceScene scene, Size size}) place,
    Map<String, Object> plugins,
    bool light, {
    Widget Function(Widget child)? around,
  }) => pumpSurface(
    tester,
    (
      name: place.scene.name,
      overrides: () => [
        ...place.scene.overrides(),
        shellThemeEngineProvider.overrideWithValue(const Mix()),
        shellSettingsProvider.overrideWith(() => _Settings(plugins)),
        batteryProvider.overrideWith(_Battery.new),
      ],
      build: (size, props) {
        final child = place.scene.build(size, props);
        return around == null ? child : around(child);
      },
      then: place.scene.then,
    ),
    place.size,
    tokens,
    colors: light ? tokens.colors.light : tokens.colors.dark,
  );

  /// The theme engine's failures while [body] runs; other errors are the
  /// scene's teardown.
  Future<List<Object>> failures(Future<void> Function() body) async {
    final seen = <Object>[];
    final before = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.library == 'denial theme engine') seen.add(details.exception);
    };
    try {
      await body();
    } finally {
      FlutterError.onError = before;
    }
    return seen;
  }

  Future<void> picture(WidgetTester tester, String name) async {
    if (shots == null) return;
    await tester.runAsync(() async {
      final board = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(surfaceBoard),
      );
      final image = await board.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  testWidgets('every piece of Mix draws in a light and a dark theme file', (
    tester,
  ) async {
    final choices = [
      for (final choice in await _choices(tester))
        if (choice.part is ShellPiece) choice,
      // The island is on until its switch is off.
      (part: ShellPieces.topOverlay as ThemePart, id: 'denial_mix.island'),
    ];
    expect({
      for (final choice in choices) choice.part.id,
    }, _places.keys.toSet());
    await settleSurface(tester);
    for (final choice in choices) {
      for (final light in [false, true]) {
        final name = '${choice.id}-${light ? 'light' : 'dark'}';
        final failed = await failures(() async {
          await show(tester, _places[choice.part.id]!, {
            'denial_mix.${choice.part.id}': choice.id,
          }, light);
        });
        expect(failed, isEmpty, reason: name);
        final slot = find.byWidgetPredicate(
          (widget) =>
              widget is ShellPieceSlot && widget.piece.id == choice.part.id,
        );
        expect(slot, findsWidgets, reason: name);
        final drawn = tester.element(slot.first);
        expect(
          ProviderScope.containerOf(drawn)
              .read(shellLookProvider)
              .of(choice.part),
          isNotNull,
          reason: name,
        );
        await picture(tester, name);
        await failures(() => settleSurface(tester));
      }
    }
  });

  testWidgets("the user's motion is Mix's own, whatever a file says", (
    tester,
  ) async {
    final choices = [
      for (final choice in await _choices(tester))
        if (choice.part is! ShellPiece) choice,
    ];
    expect({for (final choice in choices) choice.part.id}, hasLength(3));
    await settleSurface(tester);
    for (final choice in choices) {
      final values = <Object?>[];
      for (final theme in [ShellDesignTokens.denial, tokens]) {
        late WidgetRef ref;
        await pumpSurface(
          tester,
          (
            name: 'motion',
            overrides: () => [
              shellThemeEngineProvider.overrideWithValue(const Mix()),
              shellSettingsProvider.overrideWith(
                () => _Settings({'denial_mix.${choice.part.id}': choice.id}),
              ),
            ],
            build: (size, props) => Consumer(
              builder: (context, own, _) {
                ref = own;
                return const SizedBox();
              },
            ),
            then: null,
          ),
          _phone,
          theme,
        );
        final look = ref.read(shellLookProvider);
        final motion = look.of(choice.part);
        expect(motion, isNotNull, reason: choice.id);
        values.add(motion);
        await settleSurface(tester);
      }
      expect(values.first, same(values.last), reason: choice.id);
    }
  });
}
