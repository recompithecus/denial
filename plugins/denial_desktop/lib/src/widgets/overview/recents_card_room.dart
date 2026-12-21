import 'dart:math' as math;

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';

import '../../state/reference_shell_metrics.dart';
import 'overview_card_label.dart';
import 'recents_load_strip.dart';

/// Where a recents card may be when the theme fits it to its room
/// ([ShellRecentsTokens.cardFitsRoom]); null keeps Denial's centred card.
///
/// The top keeps the card's name the theme's small space under the status
/// bar. The bottom keeps the load strip, when [showsLoad], the small space
/// under the card, and the touch unit clear of the screen's bottom. The
/// strip is measured as wide as it can be (a chevron, the GPU's clock), so
/// the room does not move as the samples change.
Rect? recentsCardRoom(
  BuildContext context, {
  required Size size,
  required EdgeInsets padding,
  required bool showsLoad,
}) {
  final theme = context.shellTheme;
  final recents = theme.tokens.recents;
  if (!recents.cardFitsRoom || size.isEmpty) return null;
  final space = theme.space(ShellDensity.touch);
  final top =
      math.max(padding.top, ReferenceShellMetrics.statusBarHeight) +
      space.s +
      OverviewCardLabel.height +
      OverviewCardLabel.gap;
  var bottom = size.height - space.m;
  if (showsLoad && recents.load == ShellRecentsLoad.strip) {
    final rows = RecentsLoadStrip.rowsFor(
      context,
      size.width - 2 * RecentsLoadStrip.edge(context, size.width),
      opensApp: true,
      gpuClock: true,
    );
    bottom -= RecentsLoadStrip.heightFor(context, rows) + space.s;
  }
  return Rect.fromLTRB(0, top, size.width, math.max(top, bottom));
}
