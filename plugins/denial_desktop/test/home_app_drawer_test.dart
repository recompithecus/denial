import 'package:denial_desktop/src/launcher/widgets/home_app_drawer.dart';
import 'package:denial_desktop/src/state/osk_shape.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Shell extends ReferenceShellController {
  @override
  ReferenceShellState build() => ReferenceShellState.initial(
    ShellState(windows: const [], windowSnapshotSequence: 0, locked: false),
  );
}

/// Home under the drawer: nothing of it may show through.
const _home = Color(0xffff0000);

/// The drawer's opaque ground with transparency off.
const _ground = [0x14, 0x17, 0x1d];

/// The phone upright, 608 × 1344 lp at Denial's scale 2.
const _width = 608;
const _height = 1344;

HomeGridItem _app(String name) => HomeGridItem.app(
  DesktopApp(
    id: '$name.desktop',
    name: name,
    exec: name,
    desktopPath: '/x/$name.desktop',
    categories: const [],
  ),
);

/// Opens the drawer over a red home, with [topInset] above the shell.
Future<GlobalKey> _pumpDrawer(
  WidgetTester tester, {
  ShellTransparencyMode transparency = ShellTransparencyMode.off,
  double topInset = 0,
  void Function(HomeGridItem app)? onLaunch,
  void Function(HomeGridItem app)? onHold,
}) async {
  tester.view.physicalSize = const Size(_width * 2, _height * 2);
  tester.view.devicePixelRatio = 2;
  tester.view.viewPadding = FakeViewPadding(top: topInset * 2);
  addTearDown(tester.view.reset);
  final shot = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        referenceShellProvider.overrideWith(_Shell.new),
        oskShapeProvider.overrideWithValue((split: false, height: 1.0)),
      ],
      child: Localizations(
        locale: const Locale('en'),
        delegates: AppLocalizations.localizationsDelegates,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ShellTheme(
            data: ShellThemeData(
              transparencyMode: transparency,
              panelOpacity: 0.5,
            ),
            child: RepaintBoundary(
              key: shot,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: _home),
                  HomeAppDrawer(
                    openness: const AlwaysStoppedAnimation<double>(1),
                    slots: [_app('Files'), _app('Maps')],
                    // Taken off home.
                    offHome: [_app('Text Editor'), _app('Terminal')],
                    columns: 4,
                    onLaunch: (app, _) => onLaunch?.call(app),
                    onHold: (app, _, _) => onHold?.call(app),
                    onDrag: (_) {},
                    onDragEnd: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return shot;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  // What the search no longer finds shrinks away.
  await tester.pumpAndSettle();
}

void main() {
  for (final topInset in [0.0, 24.0]) {
    testWidgets('the first row starts below the status bar '
        '(system inset $topInset)', (tester) async {
      await _pumpDrawer(tester, topInset: topInset);
      expect(
        tester.getTopLeft(find.text('Files')).dy,
        greaterThanOrEqualTo(topInset + ReferenceShellMetrics.statusBarHeight),
      );
    });
  }

  testWidgets('with transparency off the sheet is opaque over the whole '
      'drawer', (tester) async {
    final shot = await _pumpDrawer(tester);
    final boundary =
        shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final pixels = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      return image.toByteData();
    }))!;
    // Beside the grid, from the top edge, under the status bar, to the
    // bottom edge.
    for (final y in [1, 40, 100, 400, 800, 1200, _height - 2]) {
      for (final x in [1, _width - 2]) {
        final at = (y * _width + x) * 4;
        expect(
          [for (var i = 0; i < 3; i += 1) pixels.getUint8(at + i)],
          _ground,
          reason: 'pixel ($x, $y)',
        );
      }
    }
  });

  testWidgets('the search finds an app taken off home, and only what '
      'matches', (tester) async {
    await _pumpDrawer(tester);
    expect(find.text('Files'), findsOneWidget);
    await _type(tester, 'term');
    expect(find.text('Terminal'), findsOneWidget);
    expect(find.text('Files'), findsNothing);
    expect(find.text('Maps'), findsNothing);
  });

  testWidgets('Enter opens the best match, of several words too', (
    tester,
  ) async {
    final launched = <String>[];
    await _pumpDrawer(tester, onLaunch: (app) => launched.add(app.id));
    for (final query in ['ma', 'te ed']) {
      await _type(tester, query);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }
    expect(launched, ['app:Maps.desktop', 'app:Text Editor.desktop']);
  });

  testWidgets('a hold on a found app hands it on, as in the whole list', (
    tester,
  ) async {
    final held = <String>[];
    await _pumpDrawer(tester, onHold: (app) => held.add(app.id));
    await _type(tester, 'term');
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Terminal')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await finger.up();
    await tester.pumpAndSettle();
    expect(held, ['app:Terminal.desktop']);
  });
}
