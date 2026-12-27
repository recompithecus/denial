// Where the dashboard opens: where the settings have it, or, when the theme
// asks and the user chose no other place, beside the time at the bar's end,
// with the screen edge that opens it.
import 'package:denial_desktop/src/desktop/desktop_dashboard_place.dart';
import 'package:denial_desktop/src/desktop/desktop_panel_edges.dart';
import 'package:denial_desktop/src/desktop/desktop_workspace.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _atTime = ShellTopBarTokens(dashboardAtTime: true);

DisplayLayout _layout(Size size, SystemBarSide side, {double thickness = 33}) {
  final output = DisplayOutput(
    monitorId: 1,
    name: 'DP-1',
    logicalRect: Offset.zero & size,
    pixelSize: size,
    scale: 1,
    refreshRate: 60,
  );
  return DisplayLayout(
    epoch: 1,
    globalOrigin: Offset.zero,
    logicalSize: size,
    pixelSize: size,
    engineScale: 1,
    tickerMonitorId: 1,
    systemBarMonitorId: 1,
    systemBarSide: side,
    systemBarThickness: thickness,
    outputs: [output],
  );
}

DesktopDashboardPlace _place(
  Size size, {
  SystemBarSide side = SystemBarSide.top,
  ShellTopBarTokens tokens = _atTime,
  ShellOverlaySettings overlays = const ShellOverlaySettings(),
}) => DesktopDashboardPlace(
  tokens: tokens,
  overlays: overlays,
  layout: _layout(size, side),
  outputRect: Offset.zero & size,
);

void main() {
  const size = Size(1920, 1080);

  test("Denial's place is the settings', to the pixel", () {
    const overlays = ShellOverlaySettings();
    final place = _place(size, tokens: ShellTopBarTokens.denial);
    expect(place.overlays, same(overlays));
    expect(
      place.panel(size),
      DesktopMetrics.dashboardRect(size, placement: overlays.dashboard),
    );
    expect(
      place.trigger(size),
      DesktopMetrics.dashboardTriggerRect(size, placement: overlays.dashboard),
    );
    expect(
      place.swipes(size, hasLauncher: true),
      DesktopMetrics.panelSwipes(size, overlays: overlays, hasLauncher: true),
    );
  });

  for (final size in const [
    Size(540, 1195),
    Size(1280, 800),
    Size(800, 1280),
    Size(1920, 1080),
    Size(3840, 2160),
  ]) {
    test('under the time on $size', () {
      final place = _place(size);
      final panel = place.panel(size);
      expect(panel.right, size.width - 8);
      expect(panel.top, 33 + 8);
      expect(panel.left, greaterThanOrEqualTo(0));
      expect(panel.bottom, lessThanOrEqualTo(size.height));
      // The edge that opens it is the screen's, beside it, under the bar.
      final trigger = place.trigger(size);
      expect(trigger.right, size.width);
      expect(trigger.top, 33);
      expect(trigger.overlaps(panel), isTrue);
      final swipe = place.swipes(size, hasLauncher: true).dashboard!;
      expect(swipe.edge, InputEdge.right);
      expect(swipe.rect.top, greaterThanOrEqualTo(33));
    });
  }

  test('at the end of a bar on any edge', () {
    final bottom = _place(size, side: SystemBarSide.bottom);
    expect(bottom.panel(size).bottomRight, const Offset(1912, 1080 - 33 - 8));
    expect(bottom.trigger(size).bottomRight, const Offset(1920, 1080 - 33));
    final left = _place(size, side: SystemBarSide.left);
    expect(left.panel(size).bottomLeft, const Offset(33 + 8, 1072));
    expect(left.trigger(size).left, 0);
    final right = _place(size, side: SystemBarSide.right);
    expect(right.panel(size).bottomRight, const Offset(1920 - 33 - 8, 1072));
  });

  test('without a bar there is no time to open beside', () {
    final place = _place(size, side: SystemBarSide.hidden);
    expect(place.overlays, const ShellOverlaySettings());
  });

  test('a place the user chose wins', () {
    for (final anchor in ShellPopupAnchor.values) {
      if (anchor == const ShellOverlaySettings().dashboard.anchor) continue;
      final overlays = const ShellOverlaySettings().withPlacement(
        ShellOverlaySurface.dashboard,
        const ShellOverlaySettings().dashboard.copyWith(anchor: anchor),
      );
      final place = _place(size, overlays: overlays);
      expect(place.overlays, same(overlays), reason: anchor.name);
      expect(
        place.panel(size),
        overlays.dashboard.resolve(Offset.zero & size),
        reason: anchor.name,
      );
    }
  });

  test("the size, margin and hover edge stay the user's", () {
    const settings = ShellOverlaySettings();
    final overlays = settings.withPlacement(
      ShellOverlaySurface.dashboard,
      settings.dashboard.copyWith(
        width: 500,
        height: 400,
        margin: 20,
        hoverTriggerEnabled: false,
      ),
    );
    final place = _place(size, overlays: overlays);
    expect(place.panel(size), const Rect.fromLTWH(1400, 53, 500, 400));
    expect(place.trigger(size), Rect.zero);
  });

  for (final (name, tokens, inside) in [
    ('the theme moves the hover edge under the time', _atTime, true),
    ("Denial's hover edge stays", ShellTopBarTokens.denial, false),
  ]) {
    testWidgets(name, (tester) async {
      const size = Size(1280, 800);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(tester.view.reset);
      var opened = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deskDisplayLayoutProvider.overrideWithValue(
              _layout(size, SystemBarSide.top),
            ),
          ],
          child: ShellTheme(
            data: ShellThemeData(
              tokens: ShellDesignTokens(id: 'theme', topBar: tokens),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: DesktopPanelEdgeTriggers(
                overWindows: true,
                pointer: DesktopPanelEdgePointer(),
                viewSize: size,
                shellOutputRect: Offset.zero & size,
                shellMonitorId: null,
                onOpenLauncher: () {},
                onOpenDashboard: () => opened += 1,
                onSchedulePanelClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(640, 400));
      // The bar's own end does not open it: the time is there to click.
      await mouse.moveTo(const Offset(1279.5, 16));
      expect(opened, 0);
      await mouse.moveTo(const Offset(1279.5, 60));
      expect(opened, inside ? 1 : 0);
      await mouse.moveTo(const Offset(0.5, 790));
      expect(opened, 1);
      // The settings read has no compositor to answer it: let it time out.
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
