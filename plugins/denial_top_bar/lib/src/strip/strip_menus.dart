import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:async';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../media_art.dart';
import 'strip_item.dart';
import 'strip_look.dart';
import 'strip_menu.dart';

/// A load as the strip and More write it: numbers, no chart, and a dash
/// until there are two samples to tell it from.
({String load, String? heat}) stripLoadWords(
  ShellStrings strings,
  LoadSeries series,
) {
  final current = series.current;
  final heat = series.temperatureC;
  return (
    load: current == null
        ? '–'
        : '${strings.numberValue((current * 100).round())}'
              '${strings.percentSign}',
    heat: heat == null
        ? null
        : '${strings.numberValue(heat.round())}${strings.celsiusUnit}',
  );
}

String stripBatteryLine(ShellStrings strings, BatteryStatus status) {
  final state = status.charging ? 'charging' : 'discharging';
  return '${strings.batteryTitle}, '
      '${strings.batteryLine(state, status.capacity ?? 0)}';
}

class _Rows extends StatelessWidget {
  const _Rows(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );
}

/// What plays, how far it is, and its three controls. It stays open while
/// they are pressed.
class StripMediaMenu extends ConsumerStatefulWidget {
  const StripMediaMenu({super.key});

  @override
  ConsumerState<StripMediaMenu> createState() => _StripMediaMenuState();
}

class _StripMediaMenuState extends ConsumerState<StripMediaMenu> {
  static const Duration _second = Duration(seconds: 1);

  late final Timer _clock = Timer.periodic(_second, (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    final services = ShellServicesScope.of(context);
    final strings = services.strings(context);
    final commands = ref.watch(services.mediaCommands);
    final playback = ref.watch(services.media).value ?? commands.current;
    final by = playback.artistLabel.isNotEmpty
        ? playback.artistLabel
        : playback.album.isNotEmpty
        ? playback.album
        : playback.identity;
    final length = playback.length;
    final at = formatMediaTime(playback.positionAt(DateTime.now()));
    final time = length > Duration.zero
        ? '$at / ${formatMediaTime(length)}'
        : at;
    final quiet = look.detail.copyWith(color: look.colors.textTertiary);
    final cover = look.space.xl * 2;
    return _Rows([
      Semantics(
        container: true,
        label: [playback.title, by, time].join(', '),
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: look.space.inset,
            vertical: look.space.panelPad,
          ),
          child: Row(
            children: [
              SizedBox.square(
                dimension: cover,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    look.theme.tokens.radii.nested(look.radius),
                  ),
                  child: MediaArt(
                    playback: playback,
                    fallback: ColoredBox(
                      color: look.theme.surface(ShellSurfaceTier.tier2),
                      child: ShellIcon(
                        Icons.music_note_outlined,
                        size: look.glyph,
                        color: look.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: look.space.inset),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playback.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: look.option,
                    ),
                    if (by.isNotEmpty) ...[
                      SizedBox(height: look.space.gapLine),
                      Text(
                        by,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      ),
                    ],
                    SizedBox(height: look.space.gapLine),
                    Text(time, maxLines: 1, style: quiet),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ...mediaRows(strings, commands, playback),
    ]);
  }
}

/// The controls of what plays, as rows.
List<Widget> mediaRows(
  ShellStrings strings,
  MediaCommands commands,
  MprisPlaybackState playback,
) => [
  StripMenuRow(
    name: playback.playing ? strings.mediaPause : strings.mediaPlay,
    glyph: playback.playing ? Icons.pause_outlined : Icons.play_arrow_outlined,
    enabled: playback.playing ? playback.canPause : playback.canPlay,
    onPressed: () => unawaited(commands.playPause()),
  ),
  StripMenuRow(
    name: strings.mediaNext,
    glyph: Icons.skip_next_outlined,
    enabled: playback.canGoNext,
    onPressed: () => unawaited(commands.next()),
  ),
  StripMenuRow(
    name: strings.mediaPrevious,
    glyph: Icons.skip_previous_outlined,
    enabled: playback.canGoPrevious,
    onPressed: () => unawaited(commands.previous()),
  ),
];

class StripBatteryMenu extends ConsumerWidget {
  const StripBatteryMenu({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ShellServicesScope.of(context);
    final status = ref.watch(services.battery);
    return _Rows([
      StripMenuOwner(stripBatteryLine(services.strings(context), status)),
      StripMenuRow(
        name: context.l10n.systemBarPowerSettings,
        glyph: Icons.settings_outlined,
        onPressed: () {
          onDone();
          services.openPowerSettings();
        },
      ),
    ]);
  }
}

/// The list the short bar's one workspace item opens.
class StripWorkspacesMenu extends ConsumerWidget {
  const StripWorkspacesMenu({
    super.key,
    required this.monitorId,
    required this.onDone,
  });

  final int monitorId;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ShellServicesScope.of(context);
    final strings = services.strings(context);
    final now = ref.watch(services.workspace(monitorId));
    return _Rows([
      StripMenuOwner(context.l10n.settingsWorkspacesTitle),
      for (var i = 1; i <= now.count; i++)
        StripMenuRow(
          name: strings.workspaceLabel(i),
          label: stripWorkspaceLabel(strings, now, i),
          quiet: !now.occupied.contains(i) && i != now.active,
          picked: i == now.active,
          onPressed: () {
            onDone();
            services.switchWorkspace(monitorId: monitorId, workspaceId: i);
          },
        ),
    ]);
  }
}

String stripWorkspaceLabel(
  ShellStrings strings,
  WorkspaceStatus now,
  int workspace,
) => [
  strings.workspaceLabel(workspace),
  now.occupied.contains(workspace)
      ? strings.workspaceOccupied
      : strings.workspaceEmpty,
  if (workspace == now.active) strings.workspaceActive,
].join(', ');

/// The parts that do not fit the bar, with their names.
class StripMoreMenu extends ConsumerWidget {
  const StripMoreMenu({
    super.key,
    required this.load,
    required this.media,
    required this.marks,
    required this.tray,
    required this.onDone,
  });

  final bool load;
  final bool media;

  /// The marks on now that moved here.
  final List<StatusMarkState> marks;
  final bool tray;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = StripLook.of(context);
    final services = ShellServicesScope.of(context);
    final strings = services.strings(context);
    StripMenuRow loadRow(String name, LoadSeries series) {
      final words = stripLoadWords(strings, series);
      return StripMenuRow(
        name: name,
        glyph: Icons.memory_outlined,
        value: [words.load, ?words.heat].join(' '),
      );
    }

    final cpu = load ? ref.watch(services.cpu) : null;
    return _Rows([
      StripMenuOwner(context.l10n.systemBarMore),
      if (media) const StripMediaMenu(),
      if (load)
        for (final gpu in ref.watch(services.gpus))
          loadRow(gpu.label, gpu.series),
      if (cpu != null && cpu.current != null) loadRow(strings.metricCpu, cpu),
      for (final mark in marks)
        StripMenuRow(name: mark.label, glyph: mark.icon),
      if (tray)
        ShellTrayItemScope(
          builder: _trayRow,
          menuAlignment: AlignmentDirectional.topEnd,
          menuOffset: Offset(look.menuGap, 0),
          onActivated: onDone,
          child: services.buildSystemTray(
            context,
            horizontal: false,
            foregroundColor: look.colors.textPrimary,
          ),
        ),
    ]);
  }

  static Widget _trayRow(BuildContext context, ShellTrayItemView item) {
    final look = StripLook.of(context);
    return StripTrayPill(
      item: item,
      child: StripMenuRowFace(
        name: item.title,
        style: look.option,
        leading: SizedBox.square(dimension: look.glyph, child: item.icon),
      ),
    );
  }
}

/// The pill of a tray item, whose clicks are the host's.
class StripTrayPill extends StatefulWidget {
  const StripTrayPill({super.key, required this.item, required this.child});

  final ShellTrayItemView item;
  final Widget child;

  @override
  State<StripTrayPill> createState() => _StripTrayPillState();
}

class _StripTrayPillState extends State<StripTrayPill> {
  final ShellPressState _press = ShellPressState();
  bool _hovered = false;

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _press.minimum = context.shellTokens.motion.pressHold;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        onPointerDown: (_) => _press.down(),
        onPointerUp: (_) => _press.up(),
        onPointerCancel: (_) => _press.up(),
        child: ValueListenableBuilder(
          valueListenable: _press,
          builder: (context, pressed, child) => StripPill(
            pressed: pressed,
            selected: widget.item.menuOpen,
            hovered: _hovered,
            focused: widget.item.focused,
            child: child!,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
