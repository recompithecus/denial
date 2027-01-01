import 'package:denial_desktop/src/widgets/shade/plugin_quick_tile_detail.dart';
import 'package:denial_desktop/src/widgets/shade/plugin_tile_panel_surface.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/quick_tile_detail.dart';
import 'package:denial_flutter_sdk/settings_pages.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// A plugin's tile reaches its panel only through the SDK contract: the
// shell opens it as any tile panel and hands each choice back by id.

class _Tunnel extends Notifier<({bool on, String route})> {
  @override
  ({bool on, String route}) build() => (on: true, route: 'none');

  void toggle() => state = (on: !state.on, route: state.route);

  void use(String route) => state = (on: state.on, route: route);
}

final _tunnel = NotifierProvider<_Tunnel, ({bool on, String route})>(
  _Tunnel.new,
);

class _TunnelTile with ShellQuickTileDetail implements ShellQuickTile {
  const _TunnelTile({this.settingsPage});

  /// The settings page the panel names, if any.
  final String? settingsPage;

  @override
  String get id => 'test.tunnel';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    final tunnel = ref.watch(_tunnel);
    return QuickTileState(
      icon: const IconData(0xe1b0),
      title: 'Tunnel',
      subtitle: tunnel.route,
      active: tunnel.on,
    );
  }

  @override
  void activate(WidgetRef ref) => ref.read(_tunnel.notifier).toggle();

  @override
  String panelTitle(BuildContext context) => 'Tunnel';

  @override
  QuickTileDetail watchDetail(BuildContext context, WidgetRef ref) {
    final tunnel = ref.watch(_tunnel);
    return QuickTileDetail(
      settingsPageId: settingsPage,
      sections: [
        QuickTileDetailSection(
          title: 'Routes',
          rows: [
            for (final route in ['none', 'north', 'south'])
              QuickTileDetailRow(
                id: route,
                icon: const IconData(0xe061),
                title: 'Route $route',
                selected: tunnel.route == route,
              ),
          ],
        ),
      ],
    );
  }

  @override
  void activateDetailRow(WidgetRef ref, String row) =>
      ref.read(_tunnel.notifier).use(row);
}

Widget _host(ProviderContainer container, Widget child) =>
    UncontrolledProviderScope(
      container: container,
      child: DenialLocalizationScope(
        locale: const Locale('en'),
        child: Directionality(
          textDirection: TextDirection.ltr,
          // Opaque panels: the test's dart:ui draws no backdrop blur.
          child: ShellTheme(
            data: const ShellThemeData(panelOpacity: 1),
            child: child,
          ),
        ),
      ),
    );

void main() {
  testWidgets('the panel marks the choice in use and hands choices back', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    var closed = 0;
    await tester.pumpWidget(
      _host(
        container,
        PluginTilePanelSurface(
          panel: const _TunnelTile(),
          onClose: () => closed++,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    QuickTile row(String title) => tester.widget<QuickTile>(
      find
          .ancestor(of: find.text(title), matching: find.byType(QuickTile))
          .first,
    );
    expect(find.text('Tunnel'), findsOneWidget);
    expect(find.text('Routes'), findsOneWidget);
    expect(row('Route none').active, isTrue);
    expect(row('Route north').active, isFalse);

    await tester.tap(find.text('Route north').first);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(_tunnel).route, 'north');
    expect(row('Route north').active, isTrue);
    expect(row('Route none').active, isFalse);

    // The switch does what a tap on the tile does.
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == 'CupertinoSwitch',
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(_tunnel).on, isFalse);
    expect(closed, 0);
    // No settings page, no More settings.
    expect(find.text('More settings'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('More settings opens the page that the panel names', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    var closed = 0;
    final opened = <String>[];
    await tester.pumpWidget(
      _host(
        container,
        PluginQuickTileDetailSurface(
          tile: const _TunnelTile(settingsPage: 'test.tunnel.settings'),
          onClose: () => closed++,
          openSettingsPage: (_, page) => opened.add(page),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('More settings'));
    await tester.pump(const Duration(seconds: 1));
    expect(closed, 1);
    expect(opened, [pluginSettingsPage('test.tunnel.settings')]);
    expect(opened.single, 'plugin:test.tunnel.settings');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
