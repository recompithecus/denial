import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_top_bar/denial_top_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/system_bar_services.dart';

const _modules = <String>[
  'system-bar-tray',
  'system-bar-media',
  'system-bar-battery',
  'system-bar-gpu-card0',
  'system-bar-cpu',
  'system-bar-clock',
];

/// The bar's modules stay on their output and off each other, whatever the
/// output's width.
void main() {
  Future<SystemBarServices> pump(WidgetTester tester, double width) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 200);
    addTearDown(tester.view.reset);
    final services = SystemBarServices();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ShellTheme(
            data: const ShellThemeData(
              transparencyMode: ShellTransparencyMode.off,
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: 33,
                child: DesktopSystemBar(
                  monitorId: 1,
                  side: PanelEdge.top,
                  services: services,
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

  for (final width in <double>[540, 800, 1024, 1280, 1366, 1600, 1920, 3840]) {
    testWidgets('nothing overlaps or leaves the bar at $width', (tester) async {
      await pump(tester, width);
      expect(tester.takeException(), isNull);
      final workspaces = tester.getRect(
        find.byType(DesktopSystemBarIndicatorSlot),
      );
      // What a scroll view hides of a module is not on the screen.
      Rect shown(Finder finder) => find
          .ancestor(of: finder, matching: find.byType(SingleChildScrollView))
          .evaluate()
          .map((element) => tester.getRect(find.byWidget(element.widget)))
          .fold(tester.getRect(finder), (rect, view) => rect.intersect(view));
      final parts = <String, Rect>{
        'workspaces': workspaces,
        for (final key in _modules) key: shown(find.byKey(ValueKey(key))),
      }..removeWhere((_, rect) => rect.width <= 0);
      for (final MapEntry(key: name, value: rect) in parts.entries) {
        expect(rect.left, greaterThanOrEqualTo(0), reason: name);
        expect(rect.right, lessThanOrEqualTo(width), reason: name);
        for (final MapEntry(key: other, value: beside) in parts.entries) {
          if (other == name) continue;
          expect(rect.overlaps(beside), isFalse, reason: '$name, $other');
        }
      }
      expect(parts['system-bar-tray']?.width, greaterThanOrEqualTo(22));
      expect(
        parts['system-bar-clock'],
        tester.getRect(find.byKey(const ValueKey('system-bar-clock'))),
      );
    });
  }

  testWidgets('the clock opens the dashboard on a narrow output', (
    tester,
  ) async {
    final services = await pump(tester, 540);
    tester.takeException();
    await tester.tap(find.text('10:49'), warnIfMissed: false);
    expect(services.dashboardOpened, 1);
  });
}
