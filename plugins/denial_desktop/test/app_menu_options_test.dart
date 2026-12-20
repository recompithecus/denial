import 'package:denial_desktop/src/launcher/app_menu_actions.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:test/test.dart';

const _app = DesktopApp(
  id: 'craft.desktop',
  name: 'Craft',
  exec: 'craft',
  desktopPath: '/home/s/.local/share/applications/craft.desktop',
  categories: <String>[],
);

List<AppMenuOptionKind> _kinds(DesktopAppDetails details) => [
  for (final option in appMenuOptions(app: _app, details: details)) option.kind,
];

void main() {
  const appImage = AppImageInstaller(
    '/home/s/Applications/craft.AppImage',
    desktopPath: '/home/s/.local/share/applications/craft.desktop',
  );

  test('an app with a store page shows it after App info', () {
    expect(
      _kinds(
        const DesktopAppDetails(
          installer: DroidloomInstaller('com.openai.chatgpt'),
          storePage: StoreLink('market://details?id=com.openai.chatgpt'),
        ),
      ),
      [
        AppMenuOptionKind.info,
        AppMenuOptionKind.store,
        AppMenuOptionKind.hide,
        AppMenuOptionKind.uninstall,
      ],
    );
  });

  test('an AppImage offers its website and Uninstall', () {
    expect(
      _kinds(
        const DesktopAppDetails(
          installer: appImage,
          storePage: WebsiteLink('https://github.com/a/b/releases'),
        ),
      ),
      [
        AppMenuOptionKind.info,
        AppMenuOptionKind.website,
        AppMenuOptionKind.hide,
        AppMenuOptionKind.uninstall,
      ],
    );
  });

  test('without a page there is no row for one', () {
    expect(_kinds(const DesktopAppDetails(installer: appImage)), [
      AppMenuOptionKind.info,
      AppMenuOptionKind.hide,
      AppMenuOptionKind.uninstall,
    ]);
    expect(_kinds(DesktopAppDetails.none), [
      AppMenuOptionKind.info,
      AppMenuOptionKind.hide,
    ]);
  });
}
