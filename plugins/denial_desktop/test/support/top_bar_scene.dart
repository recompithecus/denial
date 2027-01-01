// The desktop top bar with the shell's own tray and strings, over a
// wallpaper of two tones, on services a test sets: for goldens, renders and
// behaviour under any theme.
import 'package:denial_desktop/src/core/shell_plugin_services.dart';
import 'package:denial_desktop/src/desktop/system_tray_module.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_sdk/system.dart';
import 'package:denial_top_bar/denial_top_bar.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import 'surface_scenes.dart';

/// A value a test sets while the bar is up.
class Held<T> extends Notifier<T> {
  Held(this._first);
  final T _first;

  @override
  T build() => _first;

  void put(T value) => state = value;
}

typedef HeldProvider<T> = NotifierProvider<Held<T>, T>;

HeldProvider<T> _held<T>(T first) =>
    NotifierProvider<Held<T>, T>(() => Held<T>(first));

/// A theme that picks the strip, with every token the strip reads set apart
/// from Denial's.
const lineTokens = ShellDesignTokens(
  id: 'strip',
  type: ShellTypeScale(
    touch: ShellTypeSteps(
      display: ShellTypeStep(34, FontWeight.w500),
      heading: ShellTypeStep(26, FontWeight.w500),
      title: ShellTypeStep(20, FontWeight.w500),
      body: ShellTypeStep(16, FontWeight.w400),
      caption: ShellTypeStep(14, FontWeight.w400),
    ),
    pointer: ShellTypeSteps(
      display: ShellTypeStep(22, FontWeight.w500, height: 1.15),
      heading: ShellTypeStep(17, FontWeight.w500, height: 1.25),
      title: ShellTypeStep(14, FontWeight.w500, height: 1.25),
      body: ShellTypeStep(12, FontWeight.w400, height: 1.3),
      caption: ShellTypeStep(12, FontWeight.w400, height: 1.3),
    ),
    regular: FontWeight.w400,
    medium: FontWeight.w500,
  ),
  radii: ShellRadiusScale(pointerShare: 0.5),
  surfaces: ShellSurfaces.opaque,
  states: ShellStateStyle(
    opaqueTiers: true,
    inFlowOutlines: false,
    highlightInset: ShellByInput(touch: 5.5, pointer: 3),
    accentFills: false,
    pressTier: true,
  ),
  elevation: ShellElevationTokens(
    hairline: ShellByInput.both(ShellHairline(width: 1, alpha: 0.24)),
    shadow: ShellByInput.both(
      ShellElevationShadow(offset: Offset(0, 8), blur: 26, alpha: 0.45),
    ),
  ),
  topBar: ShellTopBarTokens.line,
);

class _Mark implements ShellStatusMark {
  const _Mark(this.id, this.icon, this.label);

  @override
  final String id;
  final IconData icon;
  final String label;

  @override
  StatusMarkState? watch(BuildContext context, WidgetRef ref) =>
      StatusMarkState(icon: icon, label: label);
}

/// Two marks as plugins give them for the phone's status bar.
const barMarks = <ShellStatusMark>[
  _Mark('test.silent', Icons.mode_fan_off_outlined, 'Silent mode'),
  _Mark('test.caffeine', Icons.coffee_outlined, 'Caffeine'),
];

MprisPlaybackState barTrack({
  String title = 'Weightless',
  String artist = 'Marconi Union',
}) => MprisPlaybackState(
  serviceName: 'org.mpris.MediaPlayer2.test',
  identity: 'Player',
  title: title,
  artists: [artist],
  album: '',
  artUrl: '',
  length: const Duration(minutes: 8, seconds: 9),
  position: const Duration(minutes: 2, seconds: 4),
  observedAt: DateTime(2026, 12, 19, 10, 49),
  status: MprisPlaybackStatus.paused,
  canGoNext: true,
  canGoPrevious: true,
  canPlay: true,
  canPause: true,
);

const _trayNames = ['Signal', 'Syncthing', '1Password'];

SystemTrayItem barTrayItem(int index) => SystemTrayItem(
  id: 'tray$index',
  source: SystemTrayItemSource.statusNotifier,
  title: index < _trayNames.length ? _trayNames[index] : 'App $index',
  status: index == 1
      ? SystemTrayStatus.needsAttention
      : SystemTrayStatus.active,
  iconName: '',
  iconThemePath: '',
  iconPixmap: null,
  menuAvailable: true,
  primaryOpensMenu: true,
);

SystemTrayMenuEntry _entry(int id, String label) => SystemTrayMenuEntry(
  id: id,
  label: label,
  enabled: true,
  visible: true,
  separator: label.isEmpty,
  toggleType: SystemTrayMenuToggleType.none,
  toggleState: 0,
  destructive: false,
  children: const [],
);

/// What the bar shows, and what was asked of the shell.
class BarFixture {
  BarFixture({
    int tray = 3,
    int workspaces = 4,
    int? battery = 83,
    MprisPlaybackState? track,
    bool media = true,
    double? temperature,
    double? load = 0.12,
    int gpus = 1,
    DateTime? now,
  }) : tray = _held([for (var i = 0; i < tray; i++) barTrayItem(i)]),
       workspace = _held(
         WorkspaceStatus(count: workspaces, active: 1, occupied: {1, 2}),
       ),
       workspacesEnabled = _held(workspaces > 0),
       battery = _held(BatteryStatus(capacity: battery, charging: false)),
       cpu = _held(
         LoadSeries(
           current: load,
           history: const [0.1, 0.3, 0.2, 0.12],
           temperatureC: temperature,
         ),
       ),
       gpus = _held([
         for (var i = 0; i < gpus; i++)
           GpuLoad(
             id: 'gpu$i',
             label: gpus == 1 ? 'GPU' : 'GPU $i',
             series: const LoadSeries(
               current: 0.04,
               history: [0.1, 0.02, 0.04],
             ),
           ),
       ]),
       clock = _held(
         AsyncData<DateTime>(now ?? DateTime(2026, 12, 18, 10, 49)),
       ),
       media = _held(
         AsyncData<MprisPlaybackState>(
           media ? track ?? barTrack() : MprisPlaybackState.unavailable(),
         ),
       );

  final HeldProvider<List<SystemTrayItem>> tray;
  final HeldProvider<WorkspaceStatus> workspace;
  final HeldProvider<bool> workspacesEnabled;
  final HeldProvider<BatteryStatus> battery;
  final HeldProvider<LoadSeries> cpu;
  final HeldProvider<List<GpuLoad>> gpus;
  final HeldProvider<AsyncValue<DateTime>> clock;
  final HeldProvider<AsyncValue<MprisPlaybackState>> media;

  static const noBattery = BatteryStatus(capacity: null, charging: false);

  final HeldProvider<bool> doNotDisturb = _held(false);

  /// The calls the bar made, in order.
  final List<String> calls = [];
}

class _MediaCalls implements MediaCommands {
  _MediaCalls(this.fixture, this.ref);
  final BarFixture fixture;
  final WidgetRef ref;

  @override
  MprisPlaybackState get current => ref.read(fixture.media).value!;
  @override
  Future<void> previous() async => fixture.calls.add('previous');
  @override
  Future<void> playPause() async => fixture.calls.add('playPause');
  @override
  Future<void> next() async => fixture.calls.add('next');
  @override
  Future<void> seek(Duration position) async => fixture.calls.add('seek');
  @override
  Future<void> choosePlayer(String? serviceName) async {}
}

final _bounds = Provider<Rect?>((ref) => null);
final _accent = Provider<Color>((ref) => const Color(0xffd0bcff));
final _images = Provider<AsyncValue<Uint8List?>>(
  (ref) => const AsyncData(null),
);

/// The shell's services as [BarFixture] sets them; the tray and the strings
/// are the shell's own.
class BarServices implements ShellServices {
  BarServices(this.fixture, this.ref)
    : _host = DesktopShellServices(
        ref: ref,
        onOpenPowerSettings: () {},
        onToggleLauncher: () {},
        onOpenDashboard: () {},
        onToggleDashboard: () {},
      );

  final BarFixture fixture;
  final WidgetRef ref;
  final DesktopShellServices _host;

  @override
  ProviderListenable<BatteryStatus> get battery => fixture.battery;
  @override
  ProviderListenable<LoadSeries> get cpu => fixture.cpu;
  @override
  ProviderListenable<List<GpuLoad>> get gpus => fixture.gpus;
  @override
  ProviderListenable<AsyncValue<DateTime>> get clock => fixture.clock;
  @override
  ProviderListenable<AsyncValue<MprisPlaybackState>> get media => fixture.media;
  @override
  ProviderListenable<MediaCommands> get mediaCommands => _commands;
  late final _commands = Provider<MediaCommands>(
    (_) => _MediaCalls(fixture, ref),
  );
  @override
  ProviderListenable<Color> get accent => _accent;
  @override
  ProviderListenable<AsyncValue<Uint8List?>> imageBytes(String path) => _images;
  @override
  ProviderListenable<bool> get workspacesEnabled => fixture.workspacesEnabled;
  @override
  ProviderListenable<WorkspaceStatus> workspace(int monitorId) =>
      fixture.workspace;
  @override
  void switchWorkspace({required int monitorId, required int workspaceId}) {
    fixture.calls.add('workspace $workspaceId');
    final now = ref.read(fixture.workspace);
    ref
        .read(fixture.workspace.notifier)
        .put(
          WorkspaceStatus(
            count: now.count,
            active: workspaceId,
            occupied: now.occupied,
          ),
        );
  }

  @override
  ProviderListenable<bool> get doNotDisturb => fixture.doNotDisturb;
  @override
  ProviderListenable<Rect?> monitorBounds(int monitorId) => _bounds;
  @override
  ProviderListenable<bool> get trayWantsAttention => fixture.tray.select(
    (items) =>
        items.any((item) => item.status == SystemTrayStatus.needsAttention),
  );
  @override
  ProviderListenable<bool> get trayVisible =>
      fixture.tray.select((items) => items.isNotEmpty);
  @override
  ProviderListenable<List<String>> get trayItemIds =>
      fixture.tray.select((items) => [for (final item in items) item.id]);
  @override
  Widget buildSystemTray(
    BuildContext context, {
    required bool horizontal,
    bool wrap = false,
    Color? foregroundColor,
    List<String>? itemIds,
  }) => Consumer(
    builder: (context, ref, _) => SystemTrayModule(
      horizontal: horizontal,
      wrap: wrap,
      accent: foregroundColor ?? context.shellTheme.accent,
      items: ref.watch(fixture.tray),
      onInvoke: (item, action, _) {
        fixture.calls.add('tray ${item.title} ${action.name}');
        return true;
      },
      onLoadMenu: (item) async => [
        _entry(1, 'Open ${item.title}'),
        _entry(2, 'Pause'),
        _entry(3, ''),
        _entry(4, 'Quit'),
      ],
      onInvokeMenu: (item, id) {
        fixture.calls.add('tray ${item.title} entry $id');
        return true;
      },
    ),
  );

  @override
  void openDashboard() => fixture.calls.add('dashboard');
  @override
  void openPowerSettings() => fixture.calls.add('power settings');
  @override
  MouseCursor get normalCursor => _host.normalCursor;
  @override
  MouseCursor get linkCursor => _host.linkCursor;
  @override
  ShellStrings strings(BuildContext context) => _host.strings(context);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The bar [thickness] thick on [side] of a wallpaper.
class BarOnWallpaper extends ConsumerStatefulWidget {
  const BarOnWallpaper({
    super.key,
    required this.fixture,
    this.side = PanelEdge.top,
    this.thickness = 33,
    this.marks = const [],
  });

  final BarFixture fixture;
  final PanelEdge side;
  final double thickness;
  final List<ShellStatusMark> marks;

  @override
  ConsumerState<BarOnWallpaper> createState() => _BarOnWallpaperState();
}

class _BarOnWallpaperState extends ConsumerState<BarOnWallpaper> {
  late final _services = BarServices(widget.fixture, ref);

  @override
  Widget build(BuildContext context) {
    final side = widget.side;
    return ShellDensityScope(
      density: ShellDensity.pointer,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff3d4a5c), Color(0xffb9a58c)],
          ),
        ),
        child: Overlay.wrap(
          child: Stack(
            children: [
              const Positioned.fill(child: SystemTrayMenuDismissLayer()),
              Positioned(
                left: side == PanelEdge.right ? null : 0,
                right: side == PanelEdge.left ? null : 0,
                top: side == PanelEdge.bottom ? null : 0,
                bottom: side == PanelEdge.top ? null : 0,
                width: side.isHorizontal ? null : widget.thickness,
                height: side.isHorizontal ? widget.thickness : null,
                child: DesktopSystemBar(
                  monitorId: 0,
                  side: side,
                  services: _services,
                  statusMarks: widget.marks,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [fixture]'s bar as a scene for pumpSurface.
SurfaceScene topBarScene(
  BarFixture Function() fixture, {
  String name = 'top-bar',
  PanelEdge side = PanelEdge.top,
  double thickness = 33,
  List<ShellStatusMark> marks = const [],
  Future<void> Function(WidgetTester tester)? then,
}) => (
  name: name,
  overrides: () => const [],
  build: (size, props) => BarOnWallpaper(
    fixture: fixture(),
    side: side,
    thickness: thickness,
    marks: marks,
  ),
  then: (tester, size, props) async {
    // Denial's cards spring in one after another.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await then?.call(tester);
  },
);
