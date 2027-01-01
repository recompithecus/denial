import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/launcher.dart';

import 'widgets/home_app_tile.dart';

/// An app of the drawer with what a search reads of it.
@immutable
class DrawerApp {
  const DrawerApp({
    required this.item,
    required this.name,
    required this.entry,
  });

  factory DrawerApp.of(BuildContext context, HomeGridItem item) {
    final desktop = item.app;
    final name = HomeAppTile.nameOf(context, item);
    return DrawerApp(
      item: item,
      name: name.toLowerCase(),
      entry: LauncherSearchEntry(
        name: name,
        searchableText:
            desktop?.searchableText ??
            item.localApp?.searchableTextFor(context) ??
            '',
        description: desktop?.description ?? '',
      ),
    );
  }

  final HomeGridItem item;

  /// In lowercase: the drawer's order.
  final String name;

  /// What a search reads, as the desktop launcher reads it.
  final LauncherSearchEntry entry;
}

/// What [query] finds in [apps], best first: the same apps in the same order
/// as the desktop launcher finds ([LauncherSearchIndex]). An empty query
/// finds them all.
List<HomeGridItem> searchDrawerApps(List<DrawerApp> apps, String query) => [
  for (final app in matchLauncherSearch(apps, (app) => app.entry, query))
    app.item,
];
