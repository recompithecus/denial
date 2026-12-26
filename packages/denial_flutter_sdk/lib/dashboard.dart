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

/// A colour on a tile's glyph for something that waits for the user. It says
/// nothing about whether the tile is on: that is [QuickTileState.active].
enum QuickTileTint {
  /// The tile's own ink. A theme may colour it while the tile is on.
  none,

  /// The ink of a tile that is off, also while this one is on: for a tile
  /// whose glyph takes a colour only when something waits.
  plain,

  /// Something is there to use: the theme's accent.
  refill,

  /// Something runs out soon: the theme's warning colour.
  warning,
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
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool active;
  final bool enabled;
  final bool busy;

  /// The glyph's colour, in the theme's tokens. A screen reader does not hear
  /// it: say the same in [title] or [subtitle].
  final QuickTileTint tint;
}
