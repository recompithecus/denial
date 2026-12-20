import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_desktop/src/launcher/widgets/home_app_drawer.dart';
import 'package:denial_desktop/src/launcher/widgets/home_drawer_search_field.dart';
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

/// The open drawer over [apps]. Built by name, so this test also runs where
/// local/home-holds-placed-only and local/app-long-press-menu give the
/// drawer the catalog as `apps` and an `onMenu` in place of `slots`.
Widget _drawer(List<HomeGridItem> apps) {
  final named = <Symbol, Object?>{
    #openness: const AlwaysStoppedAnimation<double>(1),
    #columns: 4,
    #onLaunch: (HomeGridItem _, Rect _) {},
    #onDrag: (double _) {},
    #onDragEnd: (double _) {},
  };
  try {
    return Function.apply(HomeAppDrawer.new, const [], {...named, #slots: apps})
        as Widget;
  } on NoSuchMethodError {
    return Function.apply(HomeAppDrawer.new, const [], {
      ...named,
      #apps: apps,
      #onMenu: (HomeGridItem _, Offset _) {},
    }) as Widget;
  }
}

/// Opens the drawer over a red home, with [topInset] above the shell.
Future<GlobalKey> _pumpDrawer(
  WidgetTester tester, {
  required ShellTransparencyMode transparency,
  double topInset = 0,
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
        launcherSourcesProvider.overrideWithValue(const []),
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
                  _drawer([
                    for (final name in ['Files', 'Maps', 'Terminal'])
                      _app(name),
                  ]),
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

void main() {
  for (final topInset in [0.0, 24.0]) {
    testWidgets('the search field starts below the status bar '
        '(system inset $topInset)', (tester) async {
      await _pumpDrawer(
        tester,
        transparency: ShellTransparencyMode.off,
        topInset: topInset,
      );
      final field = tester.getRect(find.byType(HomeDrawerSearchField));
      expect(
        field.top,
        greaterThanOrEqualTo(topInset + ReferenceShellMetrics.statusBarHeight),
      );
    });
  }

  testWidgets('with transparency off the sheet is opaque over the whole '
      'drawer', (tester) async {
    final shot = await _pumpDrawer(
      tester,
      transparency: ShellTransparencyMode.off,
    );
    final boundary =
        shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final pixels = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      return image.toByteData();
    }))!;
    // Beside the grid, from the top edge, under the status bar, to the
    // bottom edge: the field's row and the list's alike.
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
}
