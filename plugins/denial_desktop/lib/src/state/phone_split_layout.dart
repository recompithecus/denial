import 'package:denial_flutter_sdk/models.dart';
import 'package:flutter/widgets.dart';

import 'phone_split.dart';
import 'reference_shell_metrics.dart';

/// The live pair, with both surfaces from the same scene snapshot.
typedef SplitWindows = ({
  PhoneSplit pair,
  DenialWindow first,
  DenialWindow second,
});

/// Painting and input use exactly the same rectangles, including the lift.
class PhoneSplitLayout {
  PhoneSplitLayout(
    this.size,
    PhoneSplit split, {
    this.keyboard = 0,
    this.lowerFocused = false,
    double? drag,
  }) : axis = SplitAxis(size.width, size.height) {
    position = drag ?? axis.position(split.share);
    final y = -axis.lift(position, keyboard, lowerFocused);
    const bar = SplitAxis.divider;
    final after = position + bar;
    if (axis.across) {
      first = Rect.fromLTRB(0, 0, position, size.height);
      divider = Rect.fromLTWH(position, 0, bar, size.height);
      second = Rect.fromLTRB(after, 0, size.width, size.height);
      hit = Rect.fromLTRB(
        divider.center.dx - 24,
        ReferenceShellMetrics.statusBarHeight,
        divider.center.dx + 24,
        ReferenceShellMetrics.gestureRect(size).top,
      );
    } else {
      first = Rect.fromLTRB(0, y, size.width, y + position);
      divider = Rect.fromLTWH(0, position + y, size.width, bar);
      second = Rect.fromLTRB(0, y + after, size.width, y + size.height);
      final back = ReferenceShellMetrics.backGestureRects(
        size,
        bottom: size.height,
      );
      hit = Rect.fromLTRB(
        back.left.right,
        divider.center.dy - 24,
        back.right.left,
        divider.center.dy + 24,
      );
    }
  }
  final Size size;
  final double keyboard;
  final bool lowerFocused;
  final SplitAxis axis;
  late final double position;
  late final Rect first;
  late final Rect second;
  late final Rect divider;
  late final Rect hit;
  int get share => axis.share(position);
}
