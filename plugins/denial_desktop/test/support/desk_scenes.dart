// The desk's floating surfaces, and the phone's popups the phone scenes
// leave out, as scenes for pumpSurface: over a wallpaper of two tones, so
// that an outline, a shadow and see-through fills show.
import 'package:denial_desktop/src/desktop/desktop_app_menu.dart';
import 'package:denial_desktop/src/desktop/desktop_audio_device_dropdown.dart';
import 'package:denial_desktop/src/desktop/desktop_dashboard.dart';
import 'package:denial_desktop/src/desktop/system_tray_module.dart';
import 'package:denial_desktop/src/launcher/app_menu_actions.dart';
import 'package:denial_desktop/src/launcher/app_menu_style.dart';
import 'package:denial_desktop/src/launcher/widgets/app_menu_panel.dart';
import 'package:denial_desktop/src/launcher/widgets/app_undo_bar.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/system_level_hud.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/widgets/session/mobile_power_menu.dart';
import 'package:denial_desktop/src/widgets/session/power_session_surface.dart';
import 'package:denial_desktop/src/widgets/system_level_hud.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'surface_scenes.dart';

/// The desk's size in the design language's mock-ups.
const deskSize = Size(1280, 800);

late WidgetRef _ref;

/// What a desk's scene lies on, top to bottom.
List<Color> deskGround = const [Color(0xff3d4a5c), Color(0xffb9a58c)];

Widget _over(ShellDensity density, Widget child) => ShellDensityScope(
  density: density,
  child: DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: deskGround,
      ),
    ),
    child: ShellPopupHost(
      child: Consumer(
        builder: (context, ref, _) {
          _ref = ref;
          return child;
        },
      ),
    ),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// A mouse resting on [target] for the rest of the scene.
Future<void> _hover(WidgetTester tester, Finder target) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(target));
  await _settle(tester);
}

class _Power extends SessionPowerController {
  @override
  SessionPowerState build() => SessionPowerState(
    initialized: true,
    snapshot: LogindSnapshot(
      serviceAvailable: true,
      capabilities: {
        for (final action in LogindAction.values)
          action: LogindCapability.available,
      },
      inhibitors: const [],
    ),
    busyAction: null,
    confirmationAction: null,
    error: null,
  );

  @override
  Future<void> refresh() async {}
}

class _Hud extends SystemLevelHudController {
  @override
  SystemLevelHudState? build() => const SystemLevelHudState(
    kind: SystemLevelHudKind.audio,
    level: 0.6,
    muted: false,
    limitReached: false,
    visible: true,
    revision: 1,
  );
}

List<Object> _power() => [sessionPowerProvider.overrideWith(_Power.new)];
List<Object> _none() => const [];

const _app = DesktopApp(
  id: 'firefox.desktop',
  name: 'Firefox',
  exec: 'firefox',
  desktopPath: '/x/firefox.desktop',
  categories: [],
);

const _outputs = AudioDevicesState(
  devices: [
    AudioOutputDevice(
      name: 'a',
      description: 'Speakers',
      active: true,
      available: true,
    ),
    AudioOutputDevice(
      name: 'b',
      description: 'Headphones',
      active: false,
      available: true,
    ),
    AudioOutputDevice(
      name: 'c',
      description: 'Monitor',
      active: false,
      available: true,
    ),
  ],
  loading: false,
  changing: false,
  error: null,
);

SystemTrayMenuEntry _entry(
  int id,
  String label, {
  bool separator = false,
  bool destructive = false,
}) => SystemTrayMenuEntry(
  id: id,
  label: label,
  enabled: true,
  visible: true,
  separator: separator,
  toggleType: SystemTrayMenuToggleType.none,
  toggleState: 0,
  destructive: destructive,
  children: const [],
);

const _trayItem = SystemTrayItem(
  id: 'tray',
  source: SystemTrayItemSource.statusNotifier,
  title: 'Sync',
  status: SystemTrayStatus.active,
  iconName: '',
  iconThemePath: '',
  iconPixmap: null,
  menuAvailable: true,
  primaryOpensMenu: true,
);

Widget _dashboard(Size size, SurfaceProps props) => _over(
  ShellDensity.pointer,
  Align(
    alignment: const Alignment(0.9, 0),
    child: SizedBox(
      width: 380,
      height: 640,
      child: DesktopDashboard(
        onEnter: () {},
        onExit: () {},
        onOpenSettings: () {},
      ),
    ),
  ),
);

/// Every scene, all at [deskSize] but the phone's.
final List<({SurfaceScene scene, Size size})> deskScenes = [
  (
    size: deskSize,
    scene: (
      name: 'dashboard',
      overrides: _power,
      build: _dashboard,
      then: (tester, size, props) => _settle(tester),
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'power-session',
      overrides: _power,
      build: (size, props) =>
          _over(ShellDensity.pointer, const SizedBox.expand()),
      then: (tester, size, props) async {
        showPowerSessionSurface(_ref);
        await _settle(tester);
      },
    ),
  ),
  (
    // Wide enough for the test font's names.
    size: const Size(700, 1195),
    scene: (
      name: 'power-menu',
      overrides: _power,
      build: (size, props) =>
          _over(ShellDensity.touch, const SizedBox.expand()),
      then: (tester, size, props) async {
        showMobilePowerMenu(_ref);
        await _settle(tester);
      },
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'level-hud',
      overrides: () => [
        systemLevelHudProvider.overrideWith(_Hud.new),
        deskDisplayLayoutProvider.overrideWithValue(
          DisplayLayout.fallback(deskSize, 1),
        ),
      ],
      build: (size, props) => _over(
        ShellDensity.pointer,
        const Stack(children: [SystemLevelHudLayer()]),
      ),
      then: (tester, size, props) => _settle(tester),
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'app-menu',
      overrides: _none,
      build: (size, props) =>
          _over(ShellDensity.pointer, const SizedBox.expand()),
      then: (tester, size, props) async {
        await tester.runAsync(
          () => showDesktopAppMenu(
            _ref,
            app: _app,
            name: 'Firefox',
            position: const Offset(300, 200),
            undo: ValueNotifier<AppUndo?>(null),
            onDismissLauncher: () {},
          ),
        );
        await _settle(tester);
        await _hover(
          tester,
          find
              .descendant(
                of: find.byType(AppMenuPanel),
                matching: find.byType(MouseRegion),
              )
              .first,
        );
      },
    ),
  ),
  (
    size: surfacePortrait,
    scene: (
      name: 'app-menu-touch',
      overrides: _none,
      build: (size, props) =>
          _over(ShellDensity.touch, const SizedBox.expand()),
      then: (tester, size, props) async {
        await tester.runAsync(
          () => showDesktopAppMenu(
            _ref,
            app: _app,
            name: 'Firefox',
            position: const Offset(100, 200),
            undo: ValueNotifier<AppUndo?>(null),
            onDismissLauncher: () {},
            metrics: AppMenuMetrics.phone,
          ),
        );
        await _settle(tester);
      },
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'audio-outputs',
      overrides: _none,
      build: (size, props) => _over(
        ShellDensity.pointer,
        Center(
          child: SizedBox(
            width: 340,
            child: DashboardAudioDeviceDropdown(
              state: _outputs,
              onRefresh: () {},
              onSelected: (_) {},
            ),
          ),
        ),
      ),
      then: (tester, size, props) async {
        await tester.tap(find.byType(DashboardAudioExpansionButtonSurface));
        await _settle(tester);
        await _hover(tester, find.text('Headphones'));
      },
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'tray-menu',
      overrides: _none,
      build: (size, props) => _over(
        ShellDensity.pointer,
        Overlay.wrap(
          child: Align(
            alignment: const Alignment(0, -0.6),
            child: SizedBox(
              height: 32,
              child: SystemTrayModule(
                horizontal: true,
                accent: const Color(0xffd0bcff),
                items: const [_trayItem],
                onInvoke: (_, _, _) => true,
                onLoadMenu: (_) async => [
                  _entry(1, 'Open Sync'),
                  _entry(2, 'Pause'),
                  _entry(3, '', separator: true),
                  _entry(4, 'Quit', destructive: true),
                ],
                onInvokeMenu: (_, _) => true,
              ),
            ),
          ),
        ),
      ),
      then: (tester, size, props) async {
        await tester.tap(find.byKey(systemTrayItemButtonKey('tray')));
        await _settle(tester);
        await _hover(tester, find.text('Pause'));
      },
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'desk-banners',
      overrides: _none,
      build: (size, props) => _over(
        ShellDensity.pointer,
        Align(
          alignment: const Alignment(0.95, -0.9),
          child: SizedBox(
            width: 380,
            child: NotificationBannerView(
              notifications: [
                surfaceNote(
                  1,
                  'Mail',
                  'Your order has shipped',
                  'Arriving Tuesday.',
                  actions: ['Track', 'Archive'],
                ),
                surfaceNote(2, 'Messages', 'Laure', 'Dinner at 7?'),
              ],
            ),
          ),
        ),
      ),
      then: (tester, size, props) => _settle(tester),
    ),
  ),
  (
    size: surfacePortrait,
    scene: (
      name: 'undo-bar',
      overrides: _none,
      build: (size, props) => _over(
        ShellDensity.touch,
        Stack(children: [AppUndoBar(undo: _undone)]),
      ),
      then: (tester, size, props) => _settle(tester),
    ),
  ),
];

final _undone = ValueNotifier<AppUndo?>(
  AppUndo('Firefox hidden from home', onUndo: () {}),
);
