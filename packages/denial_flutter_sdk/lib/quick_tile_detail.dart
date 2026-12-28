/// A detail panel behind a plugin's quick tile, opened by a long press.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

/// A quick tile that has more than on and off. A `ShellQuickTile` that also
/// implements this opens a panel on a long press, as Wi-Fi and Bluetooth do.
/// A tile without it keeps a long press for nothing, as before.
///
/// The host draws the panel the way it draws its own: [QuickTileDetail.title]
/// with a switch that does what a tap on the tile does, then the rows in
/// their sections. The panel stays open after a row is chosen and follows
/// what [watchDetail] returns.
abstract interface class ShellQuickTileDetail {
  /// What the panel shows now, from the providers it watches through [ref].
  QuickTileDetail watchDetail(BuildContext context, WidgetRef ref);

  /// The user chose the row whose [QuickTileDetailRow.id] is [row].
  void activateDetailRow(WidgetRef ref, String row);
}

@immutable
final class QuickTileDetail {
  const QuickTileDetail({
    required this.title,
    this.sections = const [],
    this.message,
    this.loading = false,
    this.settingsPageId,
  });

  /// The panel's heading, usually the tile's title.
  final String title;

  final List<QuickTileDetailSection> sections;

  /// A notice before the sections, for a state with nothing to choose: off,
  /// no service, nothing found.
  final QuickTileDetailMessage? message;

  /// The host shows that the rows are still on their way.
  final bool loading;

  /// The id of the plugin's `ShellSettingsPage` with more about it. The host
  /// then ends the panel with a More settings button, which closes quick
  /// settings and opens that page in Settings. Null leaves the button out.
  final String? settingsPageId;
}

@immutable
final class QuickTileDetailSection {
  const QuickTileDetailSection({required this.rows, this.title});

  /// A small heading over the rows; null puts the rows under the one before.
  final String? title;

  final List<QuickTileDetailRow> rows;
}

/// One choice in the panel, drawn as a wide quick tile.
@immutable
final class QuickTileDetailRow {
  const QuickTileDetailRow({
    required this.id,
    required this.icon,
    required this.title,
    this.subtitle,
    this.selected = false,
    this.enabled = true,
    this.busy = false,
    this.semanticLabel,
  });

  /// Unique in the panel; [ShellQuickTileDetail.activateDetailRow] gets it.
  final String id;
  final IconData icon;
  final String title;
  final String? subtitle;

  /// The choice in use: the host draws it lit, as an active tile.
  final bool selected;
  final bool enabled;

  /// A change to this row is on its way.
  final bool busy;

  /// What a screen reader says; the title and subtitle without it.
  final String? semanticLabel;
}

@immutable
final class QuickTileDetailMessage {
  const QuickTileDetailMessage({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;
}
