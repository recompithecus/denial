import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/applications.dart';

import '../desktop/settings_application.dart';
import 'app_menu_style.dart';

/// What the desk launcher's app menu offers, in its order: the app's own
/// shortcuts, then the system's. Home's hold menu
/// ([HomeAppMenuLayer]) takes Hide app and Uninstall from here too.
enum AppMenuOptionKind {
  shortcut,
  info,

  /// The app's page in the store it came from.
  store,

  /// The app's own website, for an app no store carries.
  website,
  hide,
  uninstall,
}

@immutable
class AppMenuOption {
  const AppMenuOption(this.kind, {this.action});

  final AppMenuOptionKind kind;

  /// The shortcut a [AppMenuOptionKind.shortcut] row runs.
  final DesktopAppAction? action;

  /// Asks for a second tap, which the row turns red for.
  bool get destructive => kind == AppMenuOptionKind.uninstall;

  @override
  bool operator ==(Object other) =>
      other is AppMenuOption && other.kind == kind && other.action == action;

  @override
  int get hashCode => Object.hash(kind, action);
}

/// The options for [app] (null for an app with no desktop entry) with the
/// [details] its entry gives. Hiding needs a desktop entry; uninstalling
/// needs an installer that can remove the app; a store page or website
/// needs one to open.
List<AppMenuOption> appMenuOptions({
  required DesktopApp? app,
  required DesktopAppDetails details,
}) {
  return List.unmodifiable([
    for (final action in (app?.actions ?? const <DesktopAppAction>[]).take(
      AppMenuMetrics.maxShortcuts,
    ))
      AppMenuOption(AppMenuOptionKind.shortcut, action: action),
    const AppMenuOption(AppMenuOptionKind.info),
    if (details.storePage case final page?)
      AppMenuOption(
        page is WebsiteLink
            ? AppMenuOptionKind.website
            : AppMenuOptionKind.store,
      ),
    if (app != null) const AppMenuOption(AppMenuOptionKind.hide),
    if (app != null && details.installer != null)
      const AppMenuOption(AppMenuOptionKind.uninstall),
  ]);
}

/// The details of [app]'s desktop entry, with where its page opens, or
/// none.
Future<DesktopAppDetails> loadAppMenuDetails(
  WidgetRef ref,
  DesktopApp? app,
) async {
  if (app == null) return DesktopAppDetails.none;
  final DesktopAppDetails details;
  try {
    details = await ref.read(desktopAppDetailsReaderProvider).load(app);
  } on Object catch (error) {
    debugPrint('App menu: reading ${app.id} failed: $error');
    return DesktopAppDetails.none;
  }
  try {
    return details.withStorePage(
      await ref.read(appStorePagesProvider).find(details.installer),
    );
  } on Object catch (error) {
    debugPrint('App menu: finding the page of ${app.id} failed: $error');
    return details;
  }
}

/// Opens the app's page in its store, or its website.
void openStorePage(WidgetRef ref, DesktopAppDetails details) {
  final page = details.storePage;
  if (page == null) return;
  if (!ref.read(appLauncherProvider).openStorePage(page)) {
    debugPrint('App menu: opening ${page.uri} failed');
  }
}

/// Opens Settings on the app's own screen (an Android app's is Android's).
void openAppInfo(WidgetRef ref, DesktopApp app) {
  launchDenialSettings(ref, page: 'app:${app.id}');
}

/// A hidden app: how to show it again, and where home had it.
typedef AppHidden = ({DesktopAppHiding hiding, HomePlace? homePlace});

/// Hides [app] everywhere: home, the drawer and the launcher's search. Null
/// when its entry could not be written.
Future<AppHidden?> hideApp(WidgetRef ref, DesktopApp app) async {
  final homePlace = ref
      .read(homeGridControllerProvider.notifier)
      .placeOf(HomeGridItem.app(app).id);
  try {
    final hiding = await ref.read(desktopAppVisibilityProvider).hide(app);
    _refreshApps(ref);
    return (hiding: hiding, homePlace: homePlace);
  } on Object catch (error) {
    debugPrint('App menu: hiding ${app.id} failed: $error');
    return null;
  }
}

/// Undoes [hidden]: the app comes back to the catalog, and to its place on
/// home in every orientation when it had one.
Future<void> showAppAgain(WidgetRef ref, AppHidden hidden) async {
  try {
    await ref.read(desktopAppVisibilityProvider).undo(hidden.hiding);
  } on Object catch (error) {
    debugPrint('App menu: showing ${hidden.hiding.path} again failed: $error');
  }
  final controller = ref.read(homeGridControllerProvider.notifier);
  await controller.refreshDesktopApps(reason: 'manual');
  final place = hidden.homePlace;
  if (place == null) return;
  await _untilInCatalog(ref, place.id);
  controller.restoreToHome(place);
}

/// Completes once the catalog has the app with [id], or after a while,
/// should it not.
Future<void> _untilInCatalog(WidgetRef ref, String id) async {
  bool has() =>
      ref
          .read(homeGridControllerProvider)
          .value
          ?.catalog
          .any((app) => app.id == id) ??
      false;
  for (var waited = 0; waited < 40 && !has(); waited += 1) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}

/// Removes the app through [installer]; returns why it could not.
Future<String?> uninstallApp(
  WidgetRef ref,
  DesktopAppInstaller installer,
) async {
  final failure = await ref.read(appUninstallerProvider).uninstall(installer);
  if (failure == null) _refreshApps(ref);
  return failure;
}

/// The watcher notices the change too; asking now takes the app off home
/// without waiting for its debounce.
void _refreshApps(WidgetRef ref) => unawaited(
  ref
      .read(homeGridControllerProvider.notifier)
      .refreshDesktopApps(reason: 'manual'),
);

/// A message at the bottom of the screen, with Undo when [onUndo] is set.
@immutable
class AppUndo {
  const AppUndo(this.message, {this.onUndo});

  final String message;
  final VoidCallback? onUndo;
}

/// The undo bar's message, shared by home and the desk launcher.
final appUndoProvider = Provider<ValueNotifier<AppUndo?>>((ref) {
  final undo = ValueNotifier<AppUndo?>(null);
  ref.onDispose(undo.dispose);
  return undo;
});
