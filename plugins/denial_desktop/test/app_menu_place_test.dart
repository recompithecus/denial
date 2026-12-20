import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_desktop/src/launcher/app_menu_actions.dart';
import 'package:test/test.dart';

DesktopApp _app({List<DesktopAppAction> actions = const []}) => DesktopApp(
  id: 'firefox.desktop',
  name: 'Firefox',
  exec: 'firefox %U',
  desktopPath: '/usr/share/applications/firefox.desktop',
  categories: const [],
  actions: actions,
);

List<AppMenuOptionKind> _kinds(List<AppMenuOption> options) => [
  for (final option in options) option.kind,
];

void main() {
  test("the desk launcher's menu: shortcuts, App info, Hide app", () {
    final options = appMenuOptions(
      app: _app(
        actions: const [
          DesktopAppAction(
            id: 'new-window',
            name: 'New Window',
            exec: 'firefox --new-window',
          ),
        ],
      ),
      details: DesktopAppDetails.none,
    );
    expect(_kinds(options), [
      AppMenuOptionKind.shortcut,
      AppMenuOptionKind.info,
      AppMenuOptionKind.hide,
    ]);
    expect(options.first.action?.name, 'New Window');
    expect(options.any((option) => option.destructive), isFalse);
  });

  test('Uninstall shows only for an installer that can remove the app', () {
    final options = appMenuOptions(
      app: _app(),
      details: const DesktopAppDetails(
        installer: FlatpakInstaller('org.mozilla.firefox', systemWide: true),
      ),
    );
    expect(_kinds(options), [
      AppMenuOptionKind.info,
      AppMenuOptionKind.hide,
      AppMenuOptionKind.uninstall,
    ]);
    expect(options.last.destructive, isTrue);
  });

  test('an app without a desktop entry has App info alone', () {
    expect(_kinds(appMenuOptions(app: null, details: DesktopAppDetails.none)), [
      AppMenuOptionKind.info,
    ]);
  });
}
