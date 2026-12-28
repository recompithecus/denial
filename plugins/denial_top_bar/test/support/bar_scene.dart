import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/system.dart';
import 'package:denial_top_bar/denial_top_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What the bar is asked to show.
class BarFacts {
  const BarFacts({
    this.doNotDisturb = false,
    this.playing = false,
    this.media = true,
    this.occupied = const {1, 2},
    this.workspaces = 4,
    this.tray = const ['Syncthing', 'Beeper', '1Password'],
    this.trayWantsAttention = false,
    this.gpus = const ['AMD'],
    this.title = 'Says',
    this.time = '10:49',
    this.battery = 82,
  });

  final bool doNotDisturb;
  final bool playing;
  final bool media;
  final Set<int> occupied;
  final int workspaces;
  final List<String> tray;
  final bool trayWantsAttention;
  final List<String> gpus;
  final String title;
  final String time;
  final int? battery;
}

/// The bar's four states, as Simon saw them drawn.
const barStates = <String, BarFacts>{
  'rest': BarFacts(),
  'on': BarFacts(doNotDisturb: true, playing: true),
  'many': BarFacts(
    occupied: {1, 2, 3},
    tray: ['Syncthing', 'Beeper', '1Password', 'FluffyChat', 'Jellyfin'],
  ),
  'menu': BarFacts(),
};

/// Whether the [BarMark] of a name shows; every one does at first.
final barMarkOn = StateProvider.family<bool, String>((ref, label) => true);

/// A mark as a plugin gives it.
class BarMark implements ShellStatusMark {
  const BarMark(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  String get id => 'test.$label';

  @override
  StatusMarkState? watch(BuildContext context, WidgetRef ref) =>
      ref.watch(barMarkOn(label))
      ? StatusMarkState(icon: icon, label: label)
      : null;
}

/// Three marks at once.
const barMarks = <ShellStatusMark>[
  BarMark(Icons.vpn_lock_rounded, 'Tailscale'),
  BarMark(Icons.coffee_outlined, 'Caffeine'),
  BarMark(Icons.mode_fan_off_outlined, 'Silent mode'),
];

const barBoard = ValueKey<String>('bar-board');

/// Pumps the bar along [side] of an output of [size]. Blur is off: the test
/// engine has no backdrop filter of Denial's.
Future<FakeBarServices> pumpBar(
  WidgetTester tester,
  Size size, {
  BarFacts facts = const BarFacts(),
  ShellDesignTokens tokens = ShellDesignTokens.denial,
  ShellColorScheme colors = ShellColorScheme.dark,
  PanelEdge side = PanelEdge.top,
  double thickness = 33,
  double roundness = 1,
  double textScale = 1,
  List<ShellStatusMark> marks = const [],
  String fontFamily = '',
  Widget Function(String app, double size)? icon,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  final services = FakeBarServices(facts, size, icon: icon);
  final dark = colors.brightness == Brightness.dark;
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ShellTheme(
          data: ShellThemeData(
            colors: colors,
            tokens: tokens,
            transparencyMode: ShellTransparencyMode.off,
            cornerRadiusScale: roundness,
            fontFamily: fontFamily,
          ),
          child: RepaintBoundary(
            key: barBoard,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: dark
                      ? const [Color(0xff393343), Color(0xff101114)]
                      : const [Color(0xffffffff), Color(0xffd4d0df)],
                ),
              ),
              child: Overlay.wrap(
                child: Align(
                  alignment: switch (side) {
                    PanelEdge.bottom => Alignment.bottomCenter,
                    PanelEdge.left => Alignment.centerLeft,
                    PanelEdge.right => Alignment.centerRight,
                    _ => Alignment.topCenter,
                  },
                  child: SizedBox(
                    width: side.isHorizontal ? size.width : thickness,
                    height: side.isHorizontal ? thickness : size.height,
                    child: ShellDefaultTextStyle(
                      child: DesktopSystemBar(
                        monitorId: 1,
                        side: side,
                        services: services,
                        statusMarks: marks,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return services;
}

/// The host's services, with a tray of plain icons.
class FakeBarServices implements ShellServices {
  FakeBarServices(this.facts, Size output, {this.icon})
    : _output = Offset.zero & output;

  final BarFacts facts;
  final Rect _output;
  final Widget Function(String app, double size)? icon;

  /// What the bar asked the host to do.
  final List<String> calls = [];

  static final _load = LoadSeries(
    current: 0.12,
    history: [
      for (var i = 0; i < LoadSeries.capacity; i += 1)
        const [0.1, 0.12, 0.3, 0.18, 0.45, 0.2, 0.3][i % 7],
    ],
    temperatureC: 48,
  );

  late final MprisPlaybackState playback = MprisPlaybackState(
    serviceName: 'org.mpris.MediaPlayer2.test',
    identity: 'Player',
    title: facts.title,
    artists: const ['Nils Frahm'],
    album: '',
    artUrl: '',
    length: const Duration(minutes: 8),
    position: const Duration(minutes: 2),
    observedAt: DateTime.now(),
    status: facts.playing
        ? MprisPlaybackStatus.playing
        : MprisPlaybackStatus.paused,
    canGoNext: true,
    canGoPrevious: true,
    canPlay: true,
    canPause: true,
  );

  late final doNotDisturbProvider = Provider((_) => facts.doNotDisturb);
  late final _battery = Provider(
    (_) => BatteryStatus(capacity: facts.battery, charging: false),
  );
  final _cpu = Provider((_) => _load);
  late final _gpus = Provider(
    (_) => [
      for (final name in facts.gpus)
        GpuLoad(id: name, label: name, series: _load),
    ],
  );
  final _clock = Provider<AsyncValue<DateTime>>(
    (_) => AsyncData(DateTime(2026, 12, 25, 10, 49)),
  );
  late final _media = Provider<AsyncValue<MprisPlaybackState>>(
    (_) => AsyncData(facts.media ? playback : MprisPlaybackState.unavailable()),
  );
  late final _commands = Provider<MediaCommands>((_) => _Commands(this));
  final _accent = Provider((_) => const Color(0xffd0bcff));
  final _on = Provider((_) => true);
  late final _trayVisible = Provider((_) => facts.tray.isNotEmpty);
  late final _trayIds = Provider((_) => facts.tray);
  late final _attention = Provider((_) => facts.trayWantsAttention);
  late final _bounds = Provider<Rect?>((_) => _output);
  late final _workspace = Provider(
    (_) => WorkspaceStatus(
      count: facts.workspaces,
      active: 1,
      occupied: facts.occupied,
    ),
  );

  @override
  ProviderListenable<bool> get doNotDisturb => doNotDisturbProvider;
  @override
  ProviderListenable<BatteryStatus> get battery => _battery;
  @override
  ProviderListenable<LoadSeries> get cpu => _cpu;
  @override
  ProviderListenable<List<GpuLoad>> get gpus => _gpus;
  @override
  ProviderListenable<AsyncValue<DateTime>> get clock => _clock;
  @override
  ProviderListenable<AsyncValue<MprisPlaybackState>> get media => _media;
  @override
  ProviderListenable<MediaCommands> get mediaCommands => _commands;
  @override
  ProviderListenable<Color> get accent => _accent;
  @override
  ProviderListenable<bool> get workspacesEnabled => _on;
  @override
  ProviderListenable<WorkspaceStatus> workspace(int monitorId) => _workspace;
  @override
  ProviderListenable<Rect?> monitorBounds(int monitorId) => _bounds;
  @override
  ProviderListenable<bool> get trayVisible => _trayVisible;
  @override
  ProviderListenable<List<String>> get trayItemIds => _trayIds;
  @override
  ProviderListenable<bool> get trayWantsAttention => _attention;
  @override
  MouseCursor get linkCursor => MouseCursor.defer;
  @override
  MouseCursor get normalCursor => MouseCursor.defer;
  @override
  ShellStrings strings(BuildContext context) => _Strings(facts.time);
  @override
  void openDashboard() => calls.add('dashboard');
  @override
  void openPowerSettings() => calls.add('power settings');
  @override
  void switchWorkspace({required int monitorId, required int workspaceId}) =>
      calls.add('workspace $workspaceId');

  @override
  Widget buildSystemTray(
    BuildContext context, {
    required bool horizontal,
    bool wrap = false,
    Color? foregroundColor,
    List<String>? itemIds,
  }) {
    final scope = ShellTrayItemScope.maybeOf(context);
    final size = scope?.icon ?? 18;
    Widget mark(String app) => SizedBox.square(
      dimension: size + 4,
      child: Center(
        child: SizedBox.square(
          dimension: size,
          child:
              icon?.call(app, size) ??
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xff5b8def),
                  shape: BoxShape.circle,
                ),
              ),
        ),
      ),
    );
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: scope == null
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.stretch,
      children: [
        for (final (index, app) in facts.tray.indexed) ...[
          if (index > 0 && scope == null) const SizedBox.square(dimension: 4),
          GestureDetector(
            key: ValueKey('tray-$app'),
            behavior: HitTestBehavior.opaque,
            onTap: () => calls.add('tray $app'),
            child:
                scope?.builder(
                  context,
                  ShellTrayItemView(
                    title: app,
                    icon: mark(app),
                    menuOpen: false,
                    focused: false,
                  ),
                ) ??
                mark(app),
          ),
        ],
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Commands implements MediaCommands {
  const _Commands(this.services);
  final FakeBarServices services;
  @override
  MprisPlaybackState get current => services.playback;
  @override
  Future<void> previous() async => services.calls.add('previous');
  @override
  Future<void> playPause() async => services.calls.add('play or pause');
  @override
  Future<void> next() async => services.calls.add('next');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Strings implements ShellStrings {
  const _Strings(this._time);
  final String _time;
  @override
  String time(DateTime value) => _time;
  @override
  String shortDate(DateTime value) => 'Fri 25 Dec';
  @override
  String batteryLine(String state, int capacity) => '$capacity% $state';
  @override
  String numberValue(int value) => '$value';
  @override
  String workspaceLabel(int workspace) => 'Workspace $workspace';
  @override
  String get batteryTitle => 'Battery';
  @override
  String get openDashboard => 'Open dashboard';
  @override
  String get doNotDisturb => 'Do Not Disturb';
  @override
  String get moreItems => 'More';
  @override
  String get trayApps => 'Apps in the tray';
  @override
  String get percentSign => '%';
  @override
  String get celsiusUnit => '°C';
  @override
  String get metricCpu => 'CPU';
  @override
  String get mediaControls => 'Media controls';
  @override
  String get mediaNowPlaying => 'Now playing';
  @override
  String get mediaPrevious => 'Previous track';
  @override
  String get mediaNext => 'Next track';
  @override
  String get mediaPlay => 'Play';
  @override
  String get mediaPause => 'Pause';
  @override
  String get workspaceOccupied => 'occupied';
  @override
  String get workspaceEmpty => 'empty';
  @override
  String get workspaceActive => 'active';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
