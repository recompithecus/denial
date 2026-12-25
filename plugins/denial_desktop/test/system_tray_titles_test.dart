// The tray's apps as rows of the bar's menu: named, and with the same clicks
// and menus as their icons.
import 'package:denial_desktop/src/desktop/system_tray_module.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _item = SystemTrayItem(
  id: 'sync',
  source: SystemTrayItemSource.statusNotifier,
  title: 'Syncthing',
  status: SystemTrayStatus.active,
  iconName: '',
  iconThemePath: '',
  iconPixmap: null,
  menuAvailable: true,
  primaryOpensMenu: false,
);

void main() {
  testWidgets('a row names its app and opens its menu', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ShellTheme(
            data: const ShellThemeData(
              tokens: ShellDesignTokens(
                id: 'line',
                topBar: ShellTopBarTokens(style: ShellTopBarStyle.line),
              ),
            ),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 240,
                child: ShellTrayItemScope(
                  builder: (context, item) => Text(item.title),
                  menuAlignment: AlignmentDirectional.topEnd,
                  menuOffset: Offset.zero,
                  child: SystemTrayModule(
                    horizontal: false,
                    accent: const Color(0xffd0bcff),
                    items: const [_item],
                    onInvoke: (item, action, _) {
                      calls.add('${item.id} ${action.name}');
                      return true;
                    },
                    onLoadMenu: (_) async => const [
                      SystemTrayMenuEntry(
                        id: 1,
                        label: 'Pause syncing',
                        enabled: true,
                        visible: true,
                        separator: false,
                        toggleType: SystemTrayMenuToggleType.none,
                        toggleState: 0,
                        destructive: false,
                        children: [],
                      ),
                    ],
                    onInvokeMenu: (item, id) {
                      calls.add('${item.id} menu $id');
                      return true;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Syncthing'));
    await tester.pumpAndSettle();
    expect(calls, ['sync activate']);
    await tester.tap(find.text('Syncthing'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause syncing'));
    await tester.pumpAndSettle();
    expect(calls.last, 'sync menu 1');
  });
}
