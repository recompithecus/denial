// What a single tap deletes or removes is drawn as Denial's own whatever a
// theme package brings: a blank or swapped icon there clears what someone
// meant to keep. And the words that ask before an app is uninstalled are in
// no font of a package.
import 'dart:io';

import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/private_details.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/private_details_card.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'support/capture_scenes.dart';
import 'support/desk_scenes.dart';
import 'support/flow_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/hostile_font.dart';
import 'support/hostile_icons.dart';
import 'support/protected_scenes.dart' show NoStores;
import 'support/surface_scenes.dart';

const _phone = Size(608, 1344);

/// Every app can be uninstalled.
class _Details implements DesktopAppDetailsReader {
  @override
  Future<DesktopAppDetails> load(DesktopApp app) async =>
      const DesktopAppDetails(
        installer: FlatpakInstaller('org.mozilla.firefox', systemWide: true),
      );
}

/// Each scene, and the icons in it that remove something.
final _scenes = <String, (SurfaceScene, Size, List<IconData>)>{
  'a phone\'s notifications': (
    surfaceScenes.firstWhere((it) => it.name == 'history'),
    _phone,
    [Icons.clear_all_rounded],
  ),
  'the desk\'s notifications': (
    flowScenes.firstWhere((it) => it.scene.name == 'notifications').scene,
    deskSize,
    [Icons.clear_all_rounded],
  ),
  'the crosses of a notification and a group': (
    notificationGroupScenes.firstWhere((it) => it.name == 'history-grouped'),
    _phone,
    [Icons.close_rounded],
  ),
  'a card\'s own cross': (
    (
      name: 'card',
      overrides: () => const [],
      then: (tester, size, props) async {
        await tester.pump(const Duration(seconds: 1));
      },
      build: (size, props) => Center(
        child: SizedBox(
          width: 380,
          child: NotificationCard(
            notification: surfaceNote(1, 'Mail', 'Shipped', 'Tuesday.'),
            mobile: true,
            onDismiss: () {},
          ),
        ),
      ),
    ),
    deskSize,
    [Icons.close_rounded],
  ),
  'the clipboard': (
    flowScenes.firstWhere((it) => it.scene.name == 'clipboard').scene,
    deskSize,
    [Icons.clear_all_rounded, Icons.close_rounded],
  ),
  'a widget\'s frame': (
    floatingScenes.firstWhere((it) => it.scene.name == 'resize').scene,
    _phone,
    [Icons.delete_outline_rounded],
  ),
  'an app held on home': (
    surfaceScenes.firstWhere((it) => it.name == 'home-hold'),
    _phone,
    [Icons.remove_circle_outline_rounded],
  ),
  'an app held in its folder': (
    folderHoldScene,
    _phone,
    [Icons.folder_off_rounded],
  ),
  'a home page': (
    surfaceScenes.firstWhere((it) => it.name == 'editor'),
    _phone,
    [Icons.remove_rounded],
  ),
  // Its neighbours too: Delete with the pencil of Edit is as bad.
  'a capture\'s actions': (
    captureScene,
    _phone,
    [Icons.edit_rounded, Icons.share_rounded, Icons.delete_outline_rounded],
  ),
  // The same card with private details found, and once they are hidden.
  'a capture with private details': (
    _privateDetails(hidden: false),
    _phone,
    [
      Icons.manage_search_rounded,
      Icons.share_rounded,
      Icons.delete_outline_rounded,
    ],
  ),
  'a capture with its details hidden': (
    _privateDetails(hidden: true),
    _phone,
    [Icons.edit_rounded, Icons.share_rounded, Icons.delete_outline_rounded],
  ),
};

SurfaceScene _privateDetails({required bool hidden}) =>
    captureCard('private-details', [
      PrivateDetailsRows(
        details: PrivateDetails(
          const PrivateDetailsCheck(
            count: 1,
            title: '1 private detail',
            kindsText: 'Email',
            imageWidth: 100,
            imageHeight: 100,
            boxes: [],
            json: '{}',
          ),
          preview: null,
          hidden: hidden,
        ),
        actions: PrivateDetailsActions(
          onHide: () {},
          onUndo: () {},
          onNotNow: () {},
          onReview: () {},
          onEdit: () {},
          onShare: () {},
          onDelete: () {},
        ),
        grid: false,
      ),
    ]);

/// Every file that draws an icon of removal, how many, and what keeps each
/// Denial's own. A branch that adds one names it here, or the test below
/// fails.
const _drawn = <String, (int, String)>{
  'desktop/system_tray_module.dart': (1, 'removes nothing: a box half ticked'),
  'launcher/widgets/app_menu_panel.dart': (1, 'uninstall, which asks first'),
  'launcher/widgets/home_app_menu_layer.dart': (3, 'the scenes above'),
  'launcher/widgets/home_page_editor.dart': (1, 'the scenes above'),
  'launcher/widgets/home_resize_frame.dart': (1, 'the scenes above'),
  'widgets/clipboard_tray_surface.dart': (1, 'the scenes above'),
  'widgets/connectivity/bluetooth_device_list.dart': (2, 'trusted controls'),
  'widgets/connectivity/wifi_network_list.dart': (2, 'trusted controls'),
  'widgets/notification_center.dart': (1, 'the scenes above'),
  'widgets/phone_trigger_points_layer.dart': (1, 'clears a draft, not saved'),
  'widgets/screenshot_preview/private_details_card.dart': (
    1,
    'the scenes above',
  ),
  'widgets/screenshot_preview/screenshot_preview_parts.dart': (
    1,
    'the scenes above',
  ),
  'widgets/shade/mobile_notification_history_rows.dart': (
    1,
    'the scenes above',
  ),
};

final _removal = RegExp(
  r'Icons\.(?:delete|remove|clear_all|folder_off|auto_delete|'
  r'playlist_remove|person_remove)\w*',
);

void main() {
  test('every icon of removal is named here', () {
    final found = <String, int>{};
    for (final file in Directory('lib/src').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final drawn = _removal.allMatches(file.readAsStringSync()).length;
      if (drawn > 0) found[file.path.substring('lib/src/'.length)] = drawn;
    }
    expect(found, {
      for (final MapEntry(:key, :value) in _drawn.entries) key: value.$1,
    });
  });

  for (final glyphs in ShellGlyphShape.values) {
    for (final MapEntry(key: name, value: (scene, size, icons))
        in _scenes.entries) {
      testWidgets('$name, ${glyphs.name} glyphs', (tester) async {
        final family = await readHostile(tester, 'blank');
        await pumpSurface(
          tester,
          (
            name: scene.name,
            overrides: scene.overrides,
            then: scene.then,
            build: (size, props) =>
                ShellIconScope(family: family, child: scene.build(size, props)),
          ),
          size,
          ShellDesignTokens(
            id: 'hostile',
            components: ShellComponentTokens(glyphs: glyphs),
            // Where a theme asks for a cross on each card; the other cross
            // is drawn when none does.
            notifications: ShellNotificationTokens(
              grouping: ShellNotificationGrouping.appGroup,
              dismissButton: name.contains('crosses'),
            ),
          ),
        );
        while (tester.takeException() != null) {}
        for (final icon in icons) {
          final own = find.byWidgetPredicate(
            (widget) => widget is ShellBuiltInIcon && widget.icon == icon,
          );
          expect(
            own,
            name.contains('crosses') ? findsAtLeast(2) : findsWidgets,
            reason: '$icon',
          );
          expect(
            find.byWidgetPredicate(
              (widget) => widget is ShellIcon && widget.icon == icon,
            ),
            findsNothing,
            reason: '$icon',
          );
        }
        expect(
          foreignGlyphs(tester, lines: glyphs == ShellGlyphShape.bare),
          isEmpty,
        );
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      });
    }
  }

  for (final (scene, size) in [
    (surfaceScenes.firstWhere((it) => it.name == 'home-hold'), _phone),
    (
      deskScenes.firstWhere((it) => it.scene.name == 'app-menu').scene,
      deskSize,
    ),
    (
      deskScenes.firstWhere((it) => it.scene.name == 'app-menu-touch').scene,
      surfacePortrait,
    ),
  ]) {
    testWidgets('the question before an uninstall, in ${scene.name}', (
      tester,
    ) async {
      final font = await readHostileFont(tester);
      await pumpSurface(
        tester,
        (
          name: scene.name,
          overrides: () => [
            ...scene.overrides(),
            desktopAppDetailsReaderProvider.overrideWithValue(_Details()),
            appStorePagesProvider.overrideWithValue(const NoStores()),
          ],
          then: scene.then,
          build: scene.build,
        ),
        size,
        font.lying,
      );
      while (tester.takeException() != null) {}
      final words = find.textContaining('ninstall', findRichText: true);
      String said() => tester.widget<RichText>(words).text.toPlainText();
      final first = said();
      await tester.tap(words);
      await tester.pump(const Duration(milliseconds: 600));
      while (tester.takeException() != null) {}
      expect(said(), isNot(first), reason: 'it asks');
      // The rest of the menu is in the package's font: the test can tell.
      Iterable<String?> families(RichText text) {
        final style = (text.text as TextSpan).style!;
        return [style.fontFamily, ...?style.fontFamilyFallback];
      }

      expect(
        tester
            .widgetList<RichText>(find.byType(RichText))
            .where((text) => families(text).any(isPackageFont)),
        isNotEmpty,
      );
      expect(families(tester.widget(words)).where(isPackageFont), isEmpty);
      await settleSurface(tester);
      while (tester.takeException() != null) {}
    });
  }
}
