import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Which side of the lifted icon an app menu opens on.
enum AppMenuSide { above, below, left, right }

/// Where an app menu goes, and the height it may use; a menu taller than
/// that scrolls.
typedef AppMenuPlacement = ({AppMenuSide side, Rect rect});

/// The room an app menu keeps to.
@immutable
class AppMenuBounds {
  const AppMenuBounds({
    required this.screen,
    this.gap = 14,
    this.edge = 22,
    this.top = 0,
    this.bottom = 0,
  });

  final Size screen;

  /// Between the menu and the icon or its label.
  final double gap;

  /// From the screen's sides.
  final double edge;

  /// Kept clear at the top (status bar) and the bottom.
  final double top;
  final double bottom;
}

/// Places a menu of [size] for the lifted [icon] of a tile whose icon and
/// label cover [tile]: above the icon while it fits, else below the label,
/// else beside the icon on its wider side, else in the larger of above and
/// below with a scrolling list. It never leaves the screen and never covers
/// the icon. All rects share one coordinate space.
AppMenuPlacement placeAppMenu({
  required Rect icon,
  required Rect tile,
  required Size size,
  required AppMenuBounds bounds,
}) {
  final screen = bounds.screen;
  final gap = bounds.gap;
  final width = math.min(size.width, screen.width - bounds.edge * 2);
  final left = (icon.center.dx - width / 2)
      .clamp(
        bounds.edge,
        math.max(bounds.edge, screen.width - bounds.edge - width),
      )
      .toDouble();
  final above = icon.top - gap - bounds.top;
  final below = screen.height - bounds.bottom - (tile.bottom + gap);
  if (size.height <= above) {
    return (
      side: AppMenuSide.above,
      rect: Rect.fromLTWH(
        left,
        icon.top - gap - size.height,
        width,
        size.height,
      ),
    );
  }
  if (size.height <= below) {
    return (
      side: AppMenuSide.below,
      rect: Rect.fromLTWH(left, tile.bottom + gap, width, size.height),
    );
  }
  final right = screen.width - bounds.edge - (icon.right + gap);
  final leftRoom = icon.left - gap - bounds.edge;
  if (math.max(leftRoom, right) >= width) {
    final room = screen.height - bounds.top - bounds.bottom;
    final height = math.min(size.height, room);
    final top = (icon.center.dy - height / 2)
        .clamp(
          bounds.top,
          math.max(bounds.top, screen.height - bounds.bottom - height),
        )
        .toDouble();
    final onRight = right >= width;
    return (
      side: onRight ? AppMenuSide.right : AppMenuSide.left,
      rect: Rect.fromLTWH(
        onRight ? icon.right + gap : icon.left - gap - width,
        top,
        width,
        height,
      ),
    );
  }
  if (above >= below) {
    final height = math.max(0.0, above);
    return (
      side: AppMenuSide.above,
      rect: Rect.fromLTWH(left, icon.top - gap - height, width, height),
    );
  }
  return (
    side: AppMenuSide.below,
    rect: Rect.fromLTWH(left, tile.bottom + gap, width, math.max(0.0, below)),
  );
}

/// Places a pointer's menu of [size] down and right of [pointer], flipped
/// where it would leave [screen] by [edge].
Rect placePointerMenu(
  Offset pointer,
  Size size,
  Size screen, {
  double edge = 8,
}) {
  final x = pointer.dx + size.width > screen.width - edge
      ? pointer.dx - size.width
      : pointer.dx;
  final y = pointer.dy + size.height > screen.height - edge
      ? math.max(edge, pointer.dy - size.height)
      : pointer.dy;
  return Rect.fromLTWH(math.max(edge, x), y, size.width, size.height);
}

/// How far a lifted icon moves for a pull of [distance] inside a [slop]:
/// it follows at first, then ever less, and never passes half the slop.
double rubberBand(double distance, double slop) {
  if (slop <= 0) return 0;
  final travel = 0.5 * slop * (1 - 1 / (1 + distance.abs() / slop));
  return distance.isNegative ? -travel : travel;
}

/// [pull] with each axis banded by [rubberBand].
Offset rubberBandOffset(Offset pull, double slop) =>
    Offset(rubberBand(pull.dx, slop), rubberBand(pull.dy, slop));
