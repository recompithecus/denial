import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_desktop/src/launcher/photos/photo_search_providers.dart';
import 'package:denial_desktop/src/launcher/widgets/home_app_drawer.dart';
import 'package:denial_desktop/src/launcher/widgets/home_drawer_recent.dart';
import 'package:denial_desktop/src/launcher/widgets/home_drawer_search_bar.dart';
import 'package:denial_desktop/src/launcher/widgets/launcher_icon.dart';
import 'package:denial_desktop/src/state/osk_shape.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_desktop/src/state/status_bar_height.dart';
import 'package:denial_desktop/src/widgets/back_gesture_layer.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/launcher.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The keyboard in these tests: whole across the view, at its tuned height.
const OskShape _shape = (split: false, height: 1.0);

double _keyboardHeight(Size view) => ReferenceShellMetrics.edgePanelHeight(
  view,
  // The initial shell state has no shortcut row.
  shortcuts: false,
  shape: _shape,
);

/// The shell with the keyboard down, or up for the drawer's field and drawn
/// [keyboard] tall.
class _Shell extends ReferenceShellController {
  _Shell({this.keyboard = 0});

  final double keyboard;

  @override
  ReferenceShellState build() {
    reportEdgePanelExtent(keyboard);
    return ReferenceShellState.initial(
      ShellState(windows: const [], windowSnapshotSequence: 0, locked: false),
    ).copyWith(
      edgePanelVisible: keyboard > 0,
      keyboardFieldRides: keyboard > 0,
    );
  }
}

/// A plugin that finds a note for every query with an "n" in it.
class _Notes implements ShellLauncherSource {
  _Notes(this.opened);

  final List<String> opened;

  @override
  String get id => 'test.notes';

  @override
  List<LauncherResult> search(String query) => [
    if (query.contains('n'))
      LauncherResult(
        id: 'note',
        name: 'Shopping note',
        buildIcon: (_) => const SizedBox(),
        onActivate: () => opened.add('note'),
      ),
  ];
}

/// Home with the user's drawer choices.
class _Grid extends HomeGridController {
  _Grid({required this.showLabels});

  final bool showLabels;

  @override
  Future<HomeGridState> build() async =>
      HomeGridState(slots: const [], drawer: true, showLabels: showLabels);
}

/// A launch history in memory.
class _Recents implements ApplicationRecentsStore {
  _Recents(this.entries);

  final List<String> entries;

  @override
  Future<List<String>> readEntries() async => entries;

  @override
  Future<void> saveEntries(List<String> entries) async {}
}

/// Home under the drawer: nothing of it may show through.
const _home = Color(0xffff0000);

/// The drawer's opaque ground with transparency off.
const _ground = [0x14, 0x17, 0x1d];

/// The phone upright, 608 × 1344 lp at Denial's scale 2.
const _upright = Size(608, 1344);

/// The phone turned.
const _turned = Size(1344, 608);

HomeGridItem _app(String name) => HomeGridItem.app(
  DesktopApp(
    id: '$name.desktop',
    name: name,
    exec: name,
    desktopPath: '/x/$name.desktop',
    categories: const [],
  ),
);

/// Opens the drawer over a red home: Files and Maps on home, Terminal
/// taken off it, Welcome hidden by the user.
Future<GlobalKey> _pumpDrawer(
  WidgetTester tester, {
  Size size = _upright,
  ShellTransparencyMode transparency = ShellTransparencyMode.off,
  double topInset = 0,
  bool keyboard = false,
  bool showLabels = true,
  ShellDesignTokens? tokens,
  List<String> recent = const [],
  void Function(HomeGridItem app)? onLaunch,
  void Function(HomeGridItem app)? onHold,
  void Function(double velocity)? onDragEnd,
  Iterable<ShellLauncherSource> sources = const [],
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  tester.view.viewPadding = FakeViewPadding(top: topInset * 2);
  addTearDown(tester.view.reset);
  final shot = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        referenceShellProvider.overrideWith(
          () => _Shell(keyboard: keyboard ? _keyboardHeight(size) : 0),
        ),
        launcherSourcesProvider.overrideWithValue([...sources]),
        oskShapeProvider.overrideWithValue(_shape),
        homeGridControllerProvider.overrideWith(
          () => _Grid(showLabels: showLabels),
        ),
        applicationRecentsStoreProvider.overrideWithValue(_Recents(recent)),
        homeDrawerHiddenAppsProvider.overrideWith(
          (ref) async => [_app('Welcome')],
        ),
        // No photo service, as for every Denial user without one: every
        // test here holds unchanged.
        photoSearchOpenerProvider.overrideWithValue(() async => null),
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
              tokens: tokens ?? ShellDesignTokens.denial,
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
                    offHome: [_app('Terminal')],
                    columns: size.width > size.height ? 6 : 4,
                    onLaunch: (app, _) => onLaunch?.call(app),
                    onHold: (app, _, _) => onHold?.call(app),
                    onDrag: (_) {},
                    onDragEnd: (velocity) => onDragEnd?.call(velocity),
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
  await tester.pump();
  return shot;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  // The apps slide to where the search puts them.
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the search field sits at the bottom, above the gesture pill', (
    tester,
  ) async {
    await _pumpDrawer(tester);
    final field = tester.getRect(find.byType(HomeDrawerSearchBar));
    expect(field.bottom, lessThan(_upright.height));
    expect(field.top, greaterThan(_upright.height / 2));
  });

  for (final topInset in [0.0, 24.0]) {
    testWidgets('the first row starts below the status bar '
        '(system inset $topInset)', (tester) async {
      await _pumpDrawer(tester, topInset: topInset);
      expect(
        tester.getTopLeft(find.text('Files')).dy,
        greaterThanOrEqualTo(topInset + StatusBarHeight.usual),
      );
    });
  }

  testWidgets('with the keyboard up the field stands on it', (tester) async {
    await _pumpDrawer(tester, keyboard: true);
    final keyboardTop = _upright.height - _keyboardHeight(_upright);
    final field = tester.getRect(find.byType(HomeDrawerSearchBar));
    expect(field.bottom, lessThanOrEqualTo(keyboardTop));
    expect(field.bottom, greaterThan(keyboardTop - 40));
  });

  testWidgets('turned with the keyboard up, a whole row of apps still shows '
      'between the status bar and the field', (tester) async {
    await _pumpDrawer(tester, size: _turned, keyboard: true);
    final field = tester.getRect(find.byType(HomeDrawerSearchBar));
    final room = field.top - StatusBarHeight.usual;
    // An icon and its name (131) or, failing that, an icon (92).
    expect(room, greaterThanOrEqualTo(92));
    final files = tester.getRect(find.bySemanticsLabel('Files'));
    expect(files.top, greaterThanOrEqualTo(48));
    expect(files.bottom, lessThanOrEqualTo(field.top));
  });

  testWidgets('with transparency off the sheet is opaque over the whole '
      'drawer', (tester) async {
    final shot = await _pumpDrawer(tester);
    final boundary =
        shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final pixels = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      return image.toByteData();
    }))!;
    final width = _upright.width.toInt();
    for (final y in [1, 40, 100, 400, 800, 1200, _upright.height.toInt() - 2]) {
      for (final x in [1, width - 2]) {
        final at = (y * width + x) * 4;
        expect(
          [for (var i = 0; i < 3; i += 1) pixels.getUint8(at + i)],
          _ground,
          reason: 'pixel ($x, $y)',
        );
      }
    }
  });

  testWidgets('the Recent row shows the apps opened last that the drawer '
      'lists, newest first', (tester) async {
    await _pumpDrawer(
      tester,
      recent: [
        'desktop:Terminal.desktop',
        'desktop:Gone.desktop',
        'desktop:Welcome.desktop',
        'desktop:Maps.desktop',
      ],
    );
    expect(find.text('Recent'), findsOneWidget);
    final terminal = find.byKey(const ValueKey('recent:app:Terminal.desktop'));
    final maps = find.byKey(const ValueKey('recent:app:Maps.desktop'));
    expect(terminal, findsOneWidget);
    expect(maps, findsOneWidget);
    expect(
      tester.getTopLeft(terminal).dx,
      lessThan(tester.getTopLeft(maps).dx),
    );
    // Uninstalled and hidden apps are skipped.
    expect(find.byKey(const ValueKey('recent:app:Gone.desktop')), findsNothing);
    expect(
      find.byKey(const ValueKey('recent:app:Welcome.desktop')),
      findsNothing,
    );
  });

  testWidgets('without a history there is no Recent row', (tester) async {
    await _pumpDrawer(tester);
    expect(find.text('Recent'), findsNothing);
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

  testWidgets('a hidden app shows only in a search, after the shown ones', (
    tester,
  ) async {
    await _pumpDrawer(tester);
    expect(find.text('Welcome'), findsNothing);
    await _type(tester, 'welc');
    expect(find.text('Welcome'), findsOneWidget);
  });

  testWidgets('the best match sits next to the field, on the found pill', (
    tester,
  ) async {
    await _pumpDrawer(tester);
    await _type(tester, 'f');
    final pill = find.byType(HomeDrawerFoundPill);
    expect(pill, findsOneWidget);
    expect(
      find.descendant(of: pill, matching: find.text('Files')),
      findsOneWidget,
    );
    final field = tester.getRect(find.byType(HomeDrawerSearchBar));
    final files = tester.getRect(find.text('Files'));
    expect(files.bottom, lessThan(field.top));
    expect(field.top - files.bottom, lessThan(80));
  });

  testWidgets('what a search finds stands on the keyboard, next to the '
      'field', (tester) async {
    await _pumpDrawer(tester, keyboard: true);
    await _type(tester, 'f');
    final field = tester.getRect(find.byType(HomeDrawerSearchBar));
    final files = tester.getRect(find.text('Files'));
    expect(files.bottom, lessThan(field.top));
    expect(field.top - files.bottom, lessThan(80));
  });

  testWidgets('a search and back: every app is where it was', (tester) async {
    await _pumpDrawer(tester, recent: ['desktop:Maps.desktop']);
    final before = tester.getRect(find.text('Terminal'));
    await _type(tester, 'term');
    expect(tester.getRect(find.text('Terminal')).top, greaterThan(before.top));
    expect(find.text('Recent'), findsNothing);
    await _type(tester, '');
    expect(tester.getRect(find.text('Terminal')), before);
    expect(find.text('Recent'), findsOneWidget);
  });

  testWidgets('Back empties the search, then closes the drawer', (
    tester,
  ) async {
    final released = <double>[];
    await _pumpDrawer(tester, onDragEnd: released.add);
    await _type(tester, 'term');
    void back() => tester
        .widget<MobileBackGestureLayer>(find.byType(MobileBackGestureLayer))
        .onBack!();
    back();
    await tester.pumpAndSettle();
    expect(find.text('Files'), findsOneWidget);
    expect(released, isEmpty);
    back();
    expect(released.single, greaterThan(0));
  });

  testWidgets('what the launcher sources find follows the apps, and Enter '
      'opens it when no app is found', (tester) async {
    final opened = <String>[];
    final launched = <String>[];
    await _pumpDrawer(
      tester,
      sources: [_Notes(opened)],
      onLaunch: (app) => launched.add(app.id),
    );
    await _type(tester, 'min');
    expect(
      tester.getTopLeft(find.text('Shopping note')).dy,
      lessThan(tester.getTopLeft(find.text('Terminal')).dy),
    );
    await _type(tester, 'note');
    expect(find.text('Terminal'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(opened, ['note']);
    expect(launched, isEmpty);
  });

  testWidgets('Enter opens the best match', (tester) async {
    final launched = <String>[];
    await _pumpDrawer(tester, onLaunch: (app) => launched.add(app.id));
    await _type(tester, 'ma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(launched, ['app:Maps.desktop']);
  });

  testWidgets('Enter prefers a shown app to a hidden one', (tester) async {
    final launched = <String>[];
    await _pumpDrawer(tester, onLaunch: (app) => launched.add(app.id));
    // "e" finds Files, Terminal and Welcome; Welcome is hidden.
    await _type(tester, 'e');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(launched.single, isNot('app:Welcome.desktop'));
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
    await tester.pump();
    expect(held, ['app:Terminal.desktop']);
  });

  testWidgets('a theme can ask the drawer for its own denser grid: five '
      'columns of 60 lp icons upright', (tester) async {
    await _pumpDrawer(tester, tokens: _denseDrawer);
    final files = tester.getRect(find.bySemanticsLabel('Files'));
    final maps = tester.getRect(find.bySemanticsLabel('Maps'));
    final terminal = tester.getRect(find.bySemanticsLabel('Terminal'));
    // Files, Maps and Terminal share the first row of five columns.
    expect(maps.top, files.top);
    expect(terminal.top, files.top);
    final column = maps.left - files.left;
    // (608 - 2 × 22 + 11) / 5 = 115 per column.
    expect(column, closeTo(115, 0.5));
    expect(find.byType(LauncherIcon), findsWidgets);
    expect(
      tester.getSize(find.byType(LauncherIcon).first).width,
      closeTo(60, 0.5),
    );
  });

  testWidgets('with names off the drawer shows icons only', (tester) async {
    await _pumpDrawer(tester, showLabels: false);
    expect(find.text('Files'), findsNothing);
    expect(find.bySemanticsLabel('Files'), findsOneWidget);
  });
}

/// A theme that asks the drawer for a denser grid: icons 60 in columns at
/// most 88 wide, half a 22 lp unit apart, at least five.
const _denseDrawer = ShellDesignTokens(
  id: 'dense-drawer',
  space: ShellSpaceScale(touchUnit: 22, pointerUnit: 12),
  home: ShellHomeTokens(
    drawer: ShellDrawerTokens(
      icon: 60,
      tileMaxWidth: 88,
      minColumns: 5,
      columnGap: 11,
    ),
  ),
);
