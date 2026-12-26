import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/mobile_ui_metrics.dart';
import 'home_app_tile.dart' show HomeTileGround;
import 'home_drawer_metrics.dart';

/// The recent-history id the SDK records for [app]'s launch
/// ([desktopApplicationRecentId], [localApplicationRecentId]).
String? homeDrawerRecentId(HomeGridItem app) => switch (app) {
  HomeGridItem(app: final desktop?) => desktopApplicationRecentId(desktop.id),
  HomeGridItem(localApp: final local?) => localApplicationRecentId(local.id),
  _ => null,
};

/// The apps the Recent row shows: the first [limit] entries of [recent]
/// (the SDK's `applicationRecentsProvider`, newest first) that are apps in
/// [catalog], the drawer's visible apps. An entry for an app that is
/// hidden, removed or unknown is skipped; history is never written here.
List<HomeGridItem> homeDrawerRecentApps(
  List<String> recent,
  Iterable<HomeGridItem> catalog, {
  int limit = HomeDrawerMetrics.recentCount,
}) {
  final byRecentId = <String, HomeGridItem>{
    for (final app in catalog) ?homeDrawerRecentId(app): app,
  };
  final apps = <HomeGridItem>[];
  for (final id in recent) {
    if (apps.length == limit) break;
    if (byRecentId[id] case final app?) apps.add(app);
  }
  return apps;
}

/// The word above the Recent row.
class HomeDrawerRecentLabel extends StatelessWidget {
  const HomeDrawerRecentLabel({super.key});

  @override
  Widget build(BuildContext context) {
    final metrics = HomeDrawerMetrics.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: metrics.labelBelow),
      child: Text(
        context.l10n.homeDrawerRecent,
        style: ShellText.base
            .merge(metrics.recentText)
            .copyWith(color: HomeDrawerMetrics.colorsOf(context).textTertiary),
      ),
    );
  }
}

/// The best match, on a pill of the accent: what Enter opens. Simon chose
/// the accent here, and only here (20 Dec 2026). The pill stands
/// [HomeDrawerMetrics.foundOutset] out from the tile, with the theme's
/// nested corner.
class HomeDrawerFoundPill extends StatelessWidget {
  const HomeDrawerFoundPill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final metrics = HomeDrawerMetrics.of(context);
    final outset = metrics.foundOutset;
    final fill = Color.lerp(
      MobileUiMetrics.sheetBacking(theme),
      theme.onMark,
      HomeDrawerMetrics.foundAccentShare,
    )!.withValues(alpha: 1);
    final radius = theme.tokens.radii.nested(
      theme.baseRadius(ShellDensity.touch),
    );
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        Positioned(
          left: -outset,
          top: -outset,
          right: -outset,
          bottom: -outset,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(radius),
            ),
          ),
        ),
        HomeTileGround(color: fill, child: child),
      ],
    );
  }
}

/// The apps the user hid, which the drawer's search finds after the others
/// ([DesktopAppsRepository.loadHiddenApplications]). The drawer reads them
/// again each time it opens.
final homeDrawerHiddenAppsProvider =
    FutureProvider.autoDispose<List<HomeGridItem>>((ref) async {
      final hidden = await ref
          .read(desktopAppsRepositoryProvider)
          .loadHiddenApplications();
      return [for (final app in hidden) HomeGridItem.app(app)];
    });
