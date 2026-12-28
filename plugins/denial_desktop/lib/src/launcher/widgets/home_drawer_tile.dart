import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';

import 'home_app_tile.dart' show HomeTileGround;
import 'home_drawer_metrics.dart';

/// A tile of the drawer's own grid ([HomeDrawerMetrics.ownTiles]): the icon,
/// and under it the name in the theme's drawer label, in the dark scheme's
/// secondary ink so the icons lead. Without [showLabel], the icon alone.
class HomeDrawerTileFace extends StatelessWidget {
  const HomeDrawerTileFace({
    super.key,
    required this.icon,
    required this.name,
    this.showLabel = true,
  });

  final Widget icon;
  final String name;
  final bool showLabel;

  /// The dark sheet's second ink, or one that reads on the pill of the app
  /// that a search opens.
  static Color _ink(BuildContext context) {
    final own = HomeDrawerMetrics.colorsOf(context).textSecondary;
    final ground = HomeTileGround.maybeOf(context);
    return ground == null ? own : context.shellTheme.inkOn(own, [ground]);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = HomeDrawerMetrics.of(context);
    final label = metrics.label;
    return Semantics(
      button: true,
      label: name,
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox.square(dimension: metrics.icon, child: icon),
          if (showLabel && label != null) ...[
            SizedBox(height: metrics.labelGap),
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: label.copyWith(color: _ink(context)),
            ),
          ],
        ],
      ),
    );
  }
}
