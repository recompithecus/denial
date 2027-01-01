import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/system.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sparkline_geometry.dart';
import 'media_art.dart';

part 'desktop_system_bar_components.dart';
part 'desktop_system_bar_layout.dart';
part 'desktop_system_bar_line.dart';
part 'desktop_system_bar_line_items.dart';
part 'desktop_system_bar_line_look.dart';
part 'desktop_system_bar_line_menus.dart';
part 'desktop_system_bar_media.dart';
part 'desktop_workspace_indicator.dart';

/// The desktop system bar. Its strip is reserved from the window work area,
/// so windows maximize beside it while true fullscreen covers it.
///
/// The strip itself paints nothing: modules float as borderless pill cards
/// over the bare wallpaper, and every card follows the wallpaper's extracted
/// accent. Cards cluster at the trailing edge of the strip and spring in one
/// after another when the bar mounts.
const systemBarBatteryButtonKey = ValueKey<String>('system-bar-battery-button');
const systemBarClockButtonKey = ValueKey<String>('system-bar-clock-button');

class _DesktopSystemBarContent extends ConsumerStatefulWidget {
  const _DesktopSystemBarContent({
    required this.monitorId,
    required this.side,
    required this.onOpenPowerSettings,
    required this.onOpenDashboard,
  });

  static const double _edgePadding = 8.0;
  static const double _cardMargin = 5.0;
  static const double _cardGap = 8.0;

  final int monitorId;
  final PanelEdge side;
  final VoidCallback onOpenPowerSettings;
  final VoidCallback onOpenDashboard;

  @override
  ConsumerState<_DesktopSystemBarContent> createState() =>
      _DesktopSystemBarContentState();
}

class _DesktopSystemBarContentState
    extends ConsumerState<_DesktopSystemBarContent> {
  // Keep one stable BackdropKey across rebuilds so overview toggles and
  // telemetry updates do not churn BackdropGroup IDs and invalidate the
  // shared top-bar frost cache.
  final BackdropKey _backdropKey = BackdropKey();

  @override
  Widget build(BuildContext context) {
    final monitorId = widget.monitorId;
    final side = widget.side;
    final onOpenPowerSettings = widget.onOpenPowerSettings;
    final onOpenDashboard = widget.onOpenDashboard;
    final accent = WallpaperAccent(
      ref.watch(context.presentationServices.accent),
    );
    final batteryVisible = ref.watch(
      context.telemetryServices.battery.select(
        (battery) => battery.capacity != null,
      ),
    );
    final cpuVisible = ref.watch(
      context.telemetryServices.cpu.select((cpu) => cpu.current != null),
    );
    final gpuCount = ref.watch(
      context.telemetryServices.gpus.select((gpus) => gpus.length),
    );
    final mediaVisible = ref.watch(
      context.mediaServices.media.select(
        (media) => media.value?.available ?? false,
      ),
    );
    final trayVisible = ref.watch(context.trayServices.trayVisible);
    final horizontal = side.isHorizontal;
    final axis = horizontal ? Axis.horizontal : Axis.vertical;
    final tray = SingleChildScrollView(
      scrollDirection: axis,
      child: _SystemBarEntrance(
        key: const ValueKey('system-bar-tray'),
        index: 0,
        horizontal: horizontal,
        child: _SystemBarCard(
          accent: accent,
          child: _SystemTrayStatusModule(horizontal: horizontal),
        ),
      ),
    );
    final modules = Flex(
      direction: axis,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mediaVisible)
          _SystemBarEntrance(
            key: const ValueKey('system-bar-media'),
            index:
                (cpuVisible ? 1 : 0) + gpuCount + (batteryVisible ? 1 : 0) + 1,
            horizontal: horizontal,
            child: Padding(
              padding: horizontal
                  ? const EdgeInsets.only(
                      right: _DesktopSystemBarContent._cardGap,
                    )
                  : const EdgeInsets.only(
                      bottom: _DesktopSystemBarContent._cardGap,
                    ),
              child: _SystemBarCard(
                accent: accent,
                child: _MediaStatusProviderModule(accent: accent, side: side),
              ),
            ),
          ),
        if (batteryVisible)
          _SystemBarEntrance(
            key: const ValueKey('system-bar-battery'),
            index: (cpuVisible ? 1 : 0) + gpuCount + 1,
            horizontal: horizontal,
            child: Padding(
              padding: horizontal
                  ? const EdgeInsets.only(
                      right: _DesktopSystemBarContent._cardGap,
                    )
                  : const EdgeInsets.only(
                      bottom: _DesktopSystemBarContent._cardGap,
                    ),
              child: _BatteryStatusCard(
                accent: accent,
                onPressed: onOpenPowerSettings,
              ),
            ),
          ),
        if (gpuCount > 0)
          _GpuStatusCards(
            accent: accent,
            horizontal: horizontal,
            cpuVisible: cpuVisible,
          ),
        if (cpuVisible) _CpuStatusCard(accent: accent, horizontal: horizontal),
        _SystemBarEntrance(
          key: const ValueKey('system-bar-clock'),
          index: 0,
          horizontal: horizontal,
          child: _SystemBarButton(
            key: systemBarClockButtonKey,
            accent: accent,
            label: context.pluginStrings.openDashboard,
            onPressed: onOpenDashboard,
            child: _ClockStatusModule(accent: accent),
          ),
        ),
      ],
    );
    final workspacesEnabled = ref.watch(
      context.workspaceServices.workspacesEnabled,
    );
    return BackdropGroup(
      backdropKey: _backdropKey,
      child: Padding(
        padding: horizontal
            ? const EdgeInsets.symmetric(
                horizontal: _DesktopSystemBarContent._edgePadding,
                vertical: _DesktopSystemBarContent._cardMargin,
              )
            : const EdgeInsets.symmetric(
                horizontal: _DesktopSystemBarContent._cardMargin,
                vertical: _DesktopSystemBarContent._edgePadding,
              ),
        child: CustomMultiChildLayout(
          delegate: _SystemBarLayout(horizontal: horizontal),
          children: [
            if (trayVisible) LayoutId(id: _SystemBarPart.tray, child: tray),
            LayoutId(
              id: _SystemBarPart.modules,
              // Reversed: a cluster longer than its room keeps the clock in
              // sight and scrolls to the rest.
              child: SingleChildScrollView(
                scrollDirection: axis,
                reverse: true,
                child: modules,
              ),
            ),
            if (workspacesEnabled)
              LayoutId(
                id: _SystemBarPart.workspaces,
                child: DesktopSystemBarIndicatorSlot(
                  horizontal: horizontal,
                  child: _WorkspaceIndicator(
                    monitorId: monitorId,
                    horizontal: horizontal,
                    accent: accent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shrink-wraps the centered workspace pill along the bar's main axis.
///
/// System-bar cards intentionally fill the cross axis. Without this flex
/// boundary, the expanding [Stack] also gives the centered card a bounded main
/// axis, causing its backdrop-filter clip to cover the complete bar strip.
class DesktopSystemBarIndicatorSlot extends StatelessWidget {
  const DesktopSystemBarIndicatorSlot({
    required this.horizontal,
    required this.child,
    super.key,
  });

  final bool horizontal;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[child],
    );
  }
}

/// Keeps changes to tray contents out of the complete system-bar build.
class _SystemTrayStatusModule extends ConsumerWidget {
  const _SystemTrayStatusModule({required this.horizontal});

  final bool horizontal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return context.trayServices.buildSystemTray(
      context,
      horizontal: horizontal,
    );
  }
}

/// Default bar presentation, supplied entirely by the plugin package: Denial's
/// pills, or one line where the theme picks it.
class DesktopSystemBar extends StatelessWidget {
  const DesktopSystemBar({
    required this.monitorId,
    required this.side,
    required this.services,
    this.statusMarks = const [],
    super.key,
  });
  final int monitorId;
  final PanelEdge side;
  final ShellServices services;

  /// Plugins' marks, which only the line has a place for.
  final List<ShellStatusMark> statusMarks;

  @override
  Widget build(BuildContext context) => ShellServicesScope(
    services: services,
    child: switch (context.shellTokens.topBar.style) {
      ShellTopBarStyle.pills => _DesktopSystemBarContent(
        monitorId: monitorId,
        side: side,
        onOpenPowerSettings: services.openPowerSettings,
        onOpenDashboard: services.openDashboard,
      ),
      ShellTopBarStyle.line => _LineSystemBar(
        monitorId: monitorId,
        side: side,
        marks: statusMarks,
      ),
    },
  );
}

extension _PluginContext on BuildContext {
  ShellTelemetryServices get telemetryServices => ShellServicesScope.of(this);
  ShellMediaServices get mediaServices => ShellServicesScope.of(this);
  ShellWorkspaceServices get workspaceServices => ShellServicesScope.of(this);
  ShellPresentationServices get presentationServices =>
      ShellServicesScope.of(this);
  ShellTrayServices get trayServices => ShellServicesScope.of(this);
  ShellNotificationServices get notificationServices =>
      ShellServicesScope.of(this);
  ShellDesktopServices get desktopServices => ShellServicesScope.of(this);
  ShellStrings get pluginStrings => presentationServices.strings(this);
}
