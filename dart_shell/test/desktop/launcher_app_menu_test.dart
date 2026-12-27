// The launcher's app menu, on the launcher as it ships: a right click or a
// hold opens it, and what the launcher does otherwise goes on as before.
import 'package:denial_desktop/src/desktop/desktop_app_menu.dart';
import 'package:denial_desktop/src/desktop/desktop_application_launcher.dart';
import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_launcher/denial_launcher.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DesktopApp _app(int index) => DesktopApp(
  id: 'app$index.desktop',
  name: 'App $index',
  exec: 'app$index',
  desktopPath: '/usr/share/applications/app$index.desktop',
  categories: const [],
  actions: [
    DesktopAppAction(id: 'new', name: 'New $index', exec: 'app$index --new'),
  ],
);

class _Home extends HomeGridController {
  @override
  Future<HomeGridState> build() async => HomeGridState(
    slots: [for (var i = 10; i < 90; i++) HomeGridItem.app(_app(i))],
  );
}

class _Recents extends ApplicationRecentsController {
  @override
  List<String> build() => const [];
}

class _Desk {
  final launched = <String>[];
  final local = <String>[];
  final actions = <String>[];
  final info = <String>[];
  final opened = <String>[];
}

Future<_Desk> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final desk = _Desk();
  final menu = GlobalKey<DesktopAppMenuState>();
  final focus = FocusNode();
  addTearDown(focus.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        desktopLauncherProvider.overrideWithValue(const LauncherPlugin()),
        launcherSourcesProvider.overrideWithValue(const []),
        homeGridControllerProvider.overrideWith(_Home.new),
        applicationRecentsProvider.overrideWith(_Recents.new),
        localFlutterApplicationRegistryProvider.overrideWithValue(
          LocalFlutterApplicationRegistry([
            LocalFlutterApplication(
              id: 'denial.builtin',
              title: 'A Built in',
              builder: (_, _) => const SizedBox(),
            ),
          ]),
        ),
      ],
      child: MaterialApp(
        // The ink's shader is an asset, which this run has none of.
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ShellTheme(
          data: const ShellThemeData(),
          child: Material(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DesktopApplicationLauncher(
                    searchFocusNode: focus,
                    onEnter: () {},
                    onExit: () {},
                    onDismiss: () {},
                    onLaunch: (app) => desk.launched.add(app.id),
                    onLaunchLocal: (app) => desk.local.add(app.id),
                    onShowMenu: (app, position) {
                      desk.opened.add(app.id);
                      menu.currentState!.open(app, position);
                    },
                  ),
                ),
                Positioned.fill(
                  child: DesktopAppMenu(
                    key: menu,
                    onLaunchAction: (app, action) =>
                        desk.actions.add('${app.id} ${action.id}'),
                    onOpenAppInfo: (app) => desk.info.add(app.id),
                    onClosed: focus.requestFocus,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return desk;
}

/// Takes the menu away. In a debug build its overlay says that an entry was
/// not removed first (ShellOverlayHost).
Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  expect(
    '${tester.takeException() ?? '_overlay == null'}',
    contains('_overlay == null'),
  );
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  testWidgets('a right click opens it, and launches nothing', (tester) async {
    final desk = await _pump(tester);
    await tester.tap(
      find.text('App 10'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('App info'), findsOneWidget);
    expect(desk.opened, ['app10.desktop']);
    expect(desk.launched, isEmpty);
    await _end(tester);
  });

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.stylus]) {
    testWidgets('a hold by ${kind.name} opens it; the lift presses no row', (
      tester,
    ) async {
      final desk = await _pump(tester);
      final finger = await tester.startGesture(
        tester.getCenter(find.text('App 10')),
        kind: kind,
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('App info'), findsOneWidget);
      // Onto the menu, as an unsteady finger may, and up.
      await finger.moveTo(tester.getCenter(find.text('New 10')));
      await tester.pump();
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('App info'), findsOneWidget, reason: 'still open');
      expect([...desk.actions, ...desk.info, ...desk.launched], isEmpty);
      // The next tap is the choice.
      await tester.tap(find.text('App info'));
      await tester.pumpAndSettle();
      expect(desk.info, ['app10.desktop']);
      expect(desk.launched, isEmpty);
      await _end(tester);
    });
  }

  testWidgets('a tap still launches', (tester) async {
    final desk = await _pump(tester);
    await tester.tap(find.text('App 10'));
    await tester.pumpAndSettle();
    expect(desk.launched, ['app10.desktop']);
    expect(desk.opened, isEmpty);
    await _end(tester);
  });

  testWidgets('a drag that starts on an app scrolls the list', (tester) async {
    final desk = await _pump(tester);
    final before = tester.getTopLeft(find.text('App 20')).dy;
    await tester.drag(find.text('App 20'), const Offset(0, -120));
    await tester.pump();
    final after = find.text('App 20');
    expect(
      after.evaluate().isEmpty || tester.getTopLeft(after).dy < before,
      isTrue,
    );
    await tester.pumpAndSettle();
    expect([...desk.opened, ...desk.launched], isEmpty);
    await _end(tester);
  });

  testWidgets('arrow keys and Enter choose a row, Escape closes it', (
    tester,
  ) async {
    final desk = await _pump(tester);
    Future<void> open() async {
      await tester.tap(
        find.text('App 10'),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text('App info'), findsOneWidget);
    }

    await open();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(desk.actions, isEmpty);
    expect(desk.info, ['app10.desktop']);
    expect(find.text('App info'), findsNothing);

    await open();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('App info'), findsNothing);
    expect(desk.launched, isEmpty);
    await _end(tester);
  });

  testWidgets('a built-in app has no menu, and still launches', (tester) async {
    final desk = await _pump(tester);
    final app = find.text('A Built in');
    await tester.tap(
      app,
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.longPress(app);
    await tester.pumpAndSettle();
    expect(find.text('App info'), findsNothing);
    expect([...desk.opened, ...desk.local], isEmpty);
    await tester.tap(app);
    await tester.pumpAndSettle();
    expect(desk.local, ['denial.builtin']);
    await _end(tester);
  });
}
