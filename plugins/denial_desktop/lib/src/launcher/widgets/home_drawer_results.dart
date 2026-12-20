import 'package:denial_flutter_sdk/launcher.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home_grid_geometry.dart';
import 'home_app_tile.dart';
import 'home_drawer_metrics.dart';

/// The line under the field when a search finds nothing.
class HomeDrawerNothingFound extends StatelessWidget {
  const HomeDrawerNothingFound({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: HomeDrawerMetrics.emptyTop),
      child: Text(
        context.l10n.desktopNoApplicationsFound,
        textAlign: TextAlign.center,
        style: ShellText.base.copyWith(
          color: ShellColorScheme.dark.textSecondary,
          fontSize: HomeDrawerMetrics.bodySize,
          fontWeight: FontWeight.w400,
          height: 1.3,
          letterSpacing: 0,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// The line between the apps a search found and what plugins found: two
/// kinds of result.
class HomeDrawerSectionLine extends StatelessWidget {
  const HomeDrawerSectionLine({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: HomeDrawerMetrics.sectionGap),
      child: SizedBox(
        height: 1,
        child: ColoredBox(color: ShellMediaColors.lightOutline),
      ),
    );
  }
}

/// Something a launcher source found, drawn as the drawer draws an app: its
/// icon over its name.
class HomeDrawerHitTile extends ConsumerWidget {
  const HomeDrawerHitTile({super.key, required this.hit, required this.onTap});

  final LauncherSourceHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labelSize = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.appearance.homeLabelSize,
      ),
    );
    final result = hit.result;
    return Semantics(
      button: true,
      label: result.name,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            SizedBox.square(
              dimension: HomeTileMetrics.iconBox,
              child: Center(
                child: SizedBox.square(
                  dimension: HomeTileMetrics.icon,
                  child: FittedBox(child: result.buildIcon(context)),
                ),
              ),
            ),
            const SizedBox(height: HomeTileMetrics.labelGap),
            Text(
              result.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: HomeAppTile.labelStyle.copyWith(fontSize: labelSize),
            ),
          ],
        ),
      ),
    );
  }
}
