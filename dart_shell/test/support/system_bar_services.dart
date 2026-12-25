import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_sdk/system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

/// Shell services with every module of the system bar showing.
class SystemBarServices implements ShellServices {
  SystemBarServices({this.trayItems = 3, this.workspaceCount = 4});

  final int trayItems;
  final int workspaceCount;

  static const Size trayItemSize = Size(22, 22);

  static const _load = LoadSeries(
    current: 0.12,
    history: <double>[0.1, 0.12],
    temperatureC: 48,
  );

  final _battery = Provider(
    (_) => const BatteryStatus(capacity: 82, charging: false),
  );
  final _cpu = Provider((_) => _load);
  final _gpus = Provider(
    (_) => const <GpuLoad>[GpuLoad(id: 'card0', label: 'AMD', series: _load)],
  );
  final _clock = Provider<AsyncValue<DateTime>>(
    (_) => AsyncData(DateTime(2026, 12, 25, 10, 49)),
  );
  final _media = Provider<AsyncValue<MprisPlaybackState>>(
    (_) => AsyncData(playback),
  );
  final _commands = Provider<MediaCommands>((_) => const _Commands());
  final _accent = Provider((_) => const Color(0xffd0bcff));
  final _on = Provider((_) => true);
  late final _workspace = Provider(
    (_) => WorkspaceStatus(count: workspaceCount, active: 1, occupied: {1, 2}),
  );

  static final playback = MprisPlaybackState(
    serviceName: 'org.mpris.MediaPlayer2.test',
    identity: 'Player',
    title: 'Says',
    artists: const ['Nils Frahm'],
    album: '',
    artUrl: '',
    length: const Duration(minutes: 8),
    position: Duration.zero,
    observedAt: DateTime(2026),
    status: MprisPlaybackStatus.paused,
    canGoNext: true,
    canGoPrevious: true,
    canPlay: true,
    canPause: true,
  );

  int dashboardOpened = 0;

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
  ProviderListenable<bool> get trayVisible => _on;
  @override
  MouseCursor get linkCursor => MouseCursor.defer;
  @override
  MouseCursor get normalCursor => MouseCursor.defer;
  @override
  ShellStrings strings(BuildContext context) => const _Strings();
  @override
  void openDashboard() => dashboardOpened += 1;

  @override
  Widget buildSystemTray(
    BuildContext context, {
    required bool horizontal,
    bool wrap = false,
    Color? foregroundColor,
    List<String>? itemIds,
    bool titles = false,
  }) => SizedBox.fromSize(
    size: Size(trayItemSize.width * trayItems, trayItemSize.height),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Commands implements MediaCommands {
  const _Commands();
  @override
  MprisPlaybackState get current => SystemBarServices.playback;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Strings implements ShellStrings {
  const _Strings();
  @override
  String time(DateTime value) => '10:49';
  @override
  String shortDate(DateTime value) => 'Fri 25 Dec';
  @override
  String batteryLine(String state, int capacity) => '$capacity% $state';
  @override
  String numberValue(int value) => '$value';
  @override
  String workspaceLabel(int workspace) => 'Workspace $workspace';
  @override
  String get percentSign => '%';
  @override
  String get celsiusUnit => '°C';
  @override
  String get metricCpu => 'CPU';
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.isGetter ? '' : super.noSuchMethod(invocation);
}
