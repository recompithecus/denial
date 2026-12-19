import 'package:denial_desktop/src/launcher/app_menu_actions.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:test/test.dart';

const _app = DesktopApp(
  id: 'craft.desktop',
  name: 'Craft',
  exec: 'craft',
  desktopPath: '/usr/share/applications/craft.desktop',
  categories: <String>[],
);

List<AppMenuOptionKind> _kinds({
  AppMenuPlace place = AppMenuPlace.catalog,
  bool inFolder = false,
  bool canAddToHome = false,
}) => [
  for (final option in appMenuOptions(
    app: _app,
    details: DesktopAppDetails.none,
    place: place,
    inFolder: inFolder,
    canAddToHome: canAddToHome,
  ))
    option.kind,
];

void main() {
  test('home takes an app off home only, and never hides it', () {
    expect(_kinds(place: AppMenuPlace.home), [
      AppMenuOptionKind.info,
      AppMenuOptionKind.removeFromHome,
    ]);
    expect(_kinds(place: AppMenuPlace.home, inFolder: true), [
      AppMenuOptionKind.info,
      AppMenuOptionKind.removeFromFolder,
      AppMenuOptionKind.removeFromHome,
    ]);
  });

  test('the drawer adds an app to home and hides it everywhere', () {
    expect(_kinds(canAddToHome: true), [
      AppMenuOptionKind.info,
      AppMenuOptionKind.addToHome,
      AppMenuOptionKind.hide,
    ]);
    // On home already, or on the desk: no Add to home.
    expect(_kinds(), [AppMenuOptionKind.info, AppMenuOptionKind.hide]);
  });
}
