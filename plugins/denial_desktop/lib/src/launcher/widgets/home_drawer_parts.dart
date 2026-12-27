import 'package:flutter/gestures.dart'
    show LongPressGestureRecognizer, TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/applications.dart';

import '../home_grid_geometry.dart';
import 'home_app_tile.dart';
import 'home_drawer_metrics.dart';
import 'home_drawer_tile.dart';
import 'home_grid_page.dart' show HomeSlidingTile;
import 'home_item_icon.dart';
import 'home_tiles.dart';

/// The gaps around the drawer's list and field, and whether names show.
class HomeDrawerSpaces {
  const HomeDrawerSpaces({
    required this.top,
    required this.aboveField,
    required this.aboveKeyboard,
    required this.labels,
  });

  final double top;
  final double aboveField;
  final double aboveKeyboard;
  final bool labels;

  double get gaps => 2 * top + aboveField + aboveKeyboard;

  HomeDrawerSpaces withoutLabels() => HomeDrawerSpaces(
    top: top,
    aboveField: aboveField,
    aboveKeyboard: aboveKeyboard,
    labels: false,
  );
}

/// The list's scrolling, held still while the finger pulls the sheet. A
/// list shorter than the screen still takes the drag.
class HomeSheetPullPhysics extends ClampingScrollPhysics {
  const HomeSheetPullPhysics({required this.pulling, super.parent});

  final bool Function() pulling;

  @override
  HomeSheetPullPhysics applyTo(ScrollPhysics? ancestor) =>
      HomeSheetPullPhysics(pulling: pulling, parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => true;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      pulling() ? 0 : super.applyPhysicsToUserOffset(position, offset);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) => pulling() ? null : super.createBallisticSimulation(position, velocity);
}

/// An app as the drawer draws it: home's tile, or the theme's own denser one.
class HomeDrawerAppFace extends ConsumerWidget {
  const HomeDrawerAppFace({
    super.key,
    required this.app,
    this.showLabel = true,
  });

  final HomeGridItem app;
  final bool showLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      HomeDrawerMetrics.of(context).ownTiles
      ? HomeDrawerTileFace(
          icon: Center(
            child: SizedBox.square(
              dimension: HomeDrawerMetrics.of(context)
                  .ownIconSize(ref.watch(homeIconSizeProvider)),
              child: HomeItemIcon(item: app),
            ),
          ),
          name: HomeAppTile.nameOf(context, app),
          showLabel: showLabel,
        )
      : HomeGridItemCard(item: app, allowMerge: false, showLabel: showLabel);
}

/// An app of the drawer: a tap opens it, a hold hands it on.
class HomeDrawerAppTile extends ConsumerWidget {
  const HomeDrawerAppTile({
    super.key,
    required this.app,
    required this.onLaunch,
    required this.onHold,
    this.showLabel = true,
  });

  final HomeGridItem app;
  final bool showLabel;
  final void Function(HomeGridItem app, Rect iconRect) onLaunch;

  /// Null: a hold does nothing (an app the user hid).
  final void Function(HomeGridItem app, Rect tileRect, Offset global)? onHold;

  /// The tile, in global coordinates.
  static Rect? rectOf(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hold = onHold;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (tap) => tap.onTap = () {
                final rect = rectOf(context);
                if (rect != null) {
                  onLaunch(
                    app,
                    HomeDrawerMetrics.of(context)
                        .iconRectIn(rect, ref.read(homeIconSizeProvider)),
                  );
                }
              },
            ),
        if (hold != null)
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  duration: HomeSlidingTile.holdDuration,
                ),
                (recognizer) => recognizer.onLongPressStart = (details) {
                  final rect = rectOf(context);
                  if (rect != null) hold(app, rect, details.globalPosition);
                },
              ),
      },
      child: HomeDrawerAppFace(app: app, showLabel: showLabel),
    );
  }
}
