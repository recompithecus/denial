/// Cards in the desktop's dashboard and tiles in the phone's quick settings.
library;

import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

/// A card below the dashboard's own. The host draws the card around it.
@ExtensionPoint(cardinality: ContributionCardinality.zeroOrMore)
abstract interface class ShellDashboardCard {
  /// Unique, package-qualified identity.
  String get id;

  /// The card's content, as wide as the dashboard and as tall as it wants. The
  /// dashboard builds it only while it is open.
  Widget build(BuildContext context);
}

/// A tile after the phone's own in quick settings.
@ExtensionPoint(cardinality: ContributionCardinality.zeroOrMore)
abstract interface class ShellQuickTile {
  /// Unique, package-qualified identity.
  String get id;

  /// What the tile shows now, from the providers it watches through [ref]. Null
  /// leaves the tile out.
  QuickTileState? watch(BuildContext context, WidgetRef ref);

  void activate(WidgetRef ref);
}

/// A [ShellQuickTile] can also implement this to show a tall stepped slider.
/// Taps and drags select a step instead of calling [ShellQuickTile.activate].
/// A long press still opens the [ShellQuickTilePanel], if supplied.
abstract interface class ShellQuickTileRange {
  /// The zero-based step, or null while loading.
  int? watchStep(WidgetRef ref);

  /// The positive number of steps. The first fills the bar around the tile's
  /// icon, so the icon is in its middle; the others share the rest equally.
  int get stepCount;

  /// Select a zero-based step below [stepCount].
  void setStep(WidgetRef ref, int step);
}

/// A panel of its own for a [ShellQuickTile], which a long press on the tile
/// opens. The tile's class implements both; without this a long press does
/// nothing.
///
/// It looks, moves and closes as the shell's own panels, such as Wi-Fi's. The
/// shade opens over the lock screen too, and so does the panel: show nothing
/// there that only the user may see.
abstract interface class ShellQuickTilePanel {
  /// What stands at the top of the panel, in the user's language.
  String panelTitle(BuildContext context);

  /// The panel's content below its title, as wide as the panel and as tall as
  /// it wants: the shell scrolls what does not fit. The shell builds it only
  /// while the panel is open. [close] closes the panel, for instance before
  /// the content opens an application.
  Widget buildPanel(BuildContext context, {required VoidCallback close});
}

/// A colour on a tile's glyph for something that waits for the user. It says
/// nothing about whether the tile is on: that is [QuickTileState.active].
enum QuickTileTint {
  /// The tile's own ink. A theme may colour it while the tile is on.
  none,

  /// The ink of a tile that is off, also while this one is on: for a tile
  /// whose glyph takes a colour only when something waits.
  plain,

  /// Something is there to use: the theme's accent.
  accent,

  /// Something runs out soon: the theme's warning colour.
  warning,
}

/// A message in the user's language, independent of the switch, progress and
/// tap availability. The shell chooses the mark and reads [label] with the
/// tile. Keep it distinct from the subtitle and safe for the lock screen.
@immutable
final class QuickTileStatus {
  const QuickTileStatus.info(this.label) : isWarning = false;
  const QuickTileStatus.warning(this.label) : isWarning = true;

  final String label;
  final bool isWarning;
}

@immutable
final class QuickTileState {
  const QuickTileState({
    required this.icon,
    required this.title,
    this.subtitle,
    this.active = false,
    this.enabled = true,
    this.busy = false,
    this.tint = QuickTileTint.none,
    this.status,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool active;
  final bool enabled;
  final bool busy;
  final QuickTileStatus? status;

  /// The glyph's colour, in the theme's tokens. A screen reader does not hear
  /// it: say the same in [title] or [subtitle].
  final QuickTileTint tint;
}
