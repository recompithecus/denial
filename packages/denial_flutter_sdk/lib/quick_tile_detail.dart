/// A detail panel behind a plugin's quick tile, which the shell draws.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import 'dashboard.dart';

/// A [ShellQuickTilePanel] whose content the host draws, for a tile that has
/// more than on and off. The tile's class mixes it in.
///
/// The host draws it the way it draws Wi-Fi's and Bluetooth's:
/// [ShellQuickTilePanel.panelTitle] with a switch that does what a tap on the
/// tile does, then the rows in their sections. The panel stays open after a
/// row is chosen and follows what [watchDetail] returns.
mixin ShellQuickTileDetail implements ShellQuickTile, ShellQuickTilePanel {
  /// What the panel shows now, from the providers it watches through [ref].
  QuickTileDetail watchDetail(BuildContext context, WidgetRef ref);

  /// The user chose the row whose [QuickTileDetailRow.id] is [row].
  void activateDetailRow(WidgetRef ref, String row);

  /// Nothing: the host draws [watchDetail] instead.
  @override
  Widget buildPanel(BuildContext context, {required VoidCallback close}) =>
      const SizedBox.shrink();
}

@immutable
final class QuickTileDetail {
  const QuickTileDetail({
    this.sections = const [],
    this.message,
    this.loading = false,
    this.settingsPageId,
  });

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
