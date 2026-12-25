import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/phone_desk.dart';
import 'desktop_workspace.dart';

/// Where the dashboard opens on the output that holds the system bar, and the
/// screen edge that opens it.
///
/// The settings place it. A theme may put it beside the bar's time instead
/// ([ShellTopBarTokens.dashboardAtTime]); a corner or side the user chose
/// wins over that. The settings keep only what differs from Denial's
/// defaults, so Denial's own corner stands for no choice. The size, the
/// margin and whether the edge opens it stay the user's.
@immutable
class DesktopDashboardPlace {
  const DesktopDashboardPlace._(this.overlays, this._output, this._bar);

  factory DesktopDashboardPlace({
    required ShellTopBarTokens tokens,
    required ShellOverlaySettings overlays,
    required DisplayLayout? layout,
    required Rect? outputRect,
  }) {
    final chosen =
        overlays.dashboard.anchor !=
        const ShellOverlaySettings().dashboard.anchor;
    final bar = layout == null || outputRect == null
        ? Rect.zero
        : layout.systemBarRectWithin(outputRect);
    if (!tokens.dashboardAtTime || chosen || bar.isEmpty) {
      return DesktopDashboardPlace._(overlays, outputRect, null);
    }
    final side = layout!.systemBarSide;
    return DesktopDashboardPlace._(
      overlays.withPlacement(
        ShellOverlaySurface.dashboard,
        overlays.dashboard.copyWith(
          // The time ends the bar.
          anchor: switch (side) {
            SystemBarSide.bottom ||
            SystemBarSide.right => ShellPopupAnchor.bottomRight,
            SystemBarSide.left => ShellPopupAnchor.bottomLeft,
            SystemBarSide.top ||
            SystemBarSide.hidden => ShellPopupAnchor.topRight,
          },
        ),
      ),
      outputRect,
      (side: side, rect: bar),
    );
  }

  /// The place now, rebuilding [context]'s widget when it changes.
  factory DesktopDashboardPlace.watch(
    BuildContext context,
    WidgetRef ref, {
    required Rect? outputRect,
  }) {
    final tokens = context.shellTokens.topBar;
    return DesktopDashboardPlace(
      tokens: tokens,
      overlays: ref.watch(
        shellSettingsProvider.select((settings) => settings.overlays),
      ),
      layout: tokens.dashboardAtTime
          ? ref.watch(deskDisplayLayoutProvider)
          : null,
      outputRect: outputRect,
    );
  }

  /// The settings with the dashboard's placement as it applies.
  final ShellOverlaySettings overlays;
  final Rect? _output;
  final ({SystemBarSide side, Rect rect})? _bar;

  /// The output without the bar, for a dashboard that opens beside it.
  Rect? get _besideBar => switch (_bar) {
    null => _output,
    (side: SystemBarSide.top, :final rect) => Rect.fromLTRB(
      _output!.left,
      rect.bottom,
      _output.right,
      _output.bottom,
    ),
    (side: SystemBarSide.bottom, :final rect) => Rect.fromLTRB(
      _output!.left,
      _output.top,
      _output.right,
      rect.top,
    ),
    (side: SystemBarSide.left, :final rect) => Rect.fromLTRB(
      rect.right,
      _output!.top,
      _output.right,
      _output.bottom,
    ),
    (side: _, :final rect) => Rect.fromLTRB(
      _output!.left,
      _output.top,
      rect.left,
      _output.bottom,
    ),
  };

  /// Where the screen's edge opens the dashboard: clear of a bar along the
  /// top or bottom, whose own items end there.
  Rect? get _edges =>
      _bar == null || !_bar.side.isHorizontal ? _output : _besideBar;

  /// The open dashboard.
  Rect panel(Size viewSize) => DesktopMetrics.dashboardRect(
    viewSize,
    outputRect: _besideBar,
    placement: overlays.dashboard,
  );

  /// The strip that opens it when the pointer reaches it.
  Rect trigger(Size viewSize) => DesktopMetrics.dashboardTriggerRect(
    viewSize,
    outputRect: _edges,
    placement: overlays.dashboard,
  );

  /// Where a finger swipes in to open the launcher and the dashboard.
  ({DesktopPanelSwipe? launcher, DesktopPanelSwipe? dashboard}) swipes(
    Size viewSize, {
    required bool hasLauncher,
  }) {
    final swipes = DesktopMetrics.panelSwipes(
      viewSize,
      outputRect: _output,
      overlays: overlays,
      hasLauncher: hasLauncher,
    );
    final dashboard = swipes.dashboard;
    final edges = _edges;
    if (_bar == null || dashboard == null || edges == null) return swipes;
    return (
      launcher: swipes.launcher,
      dashboard: (rect: dashboard.rect.intersect(edges), edge: dashboard.edge),
    );
  }
}
