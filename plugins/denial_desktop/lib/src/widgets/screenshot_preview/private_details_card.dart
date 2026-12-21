import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../mobile_ui_metrics.dart';
import 'private_details.dart';
import 'private_details_plan.dart';
import 'screenshot_preview_parts.dart';
import 'screenshot_preview_plan.dart';

/// What the grown card's buttons do.
class PrivateDetailsActions {
  const PrivateDetailsActions({
    required this.onHide,
    required this.onUndo,
    required this.onNotNow,
    required this.onReview,
    required this.onEdit,
    required this.onShare,
    required this.onDelete,
  });

  final VoidCallback onHide;
  final VoidCallback onUndo;
  final VoidCallback onNotNow;

  /// Null without the editor; Review, Edit and Share are then absent.
  final VoidCallback? onReview;
  final VoidCallback? onEdit;
  final VoidCallback? onShare;
  final VoidCallback onDelete;
}

/// The grown card's words and rows in [grown]'s rects: "3 private details"
/// with the kinds and Not now, then Hide 3, Review, Share, Delete; once
/// hidden, "3 details hidden" with Undo, then Edit, Share, Delete.
List<(Rect, Widget)> privateDetailsParts(
  ScreenshotPreviewGrown grown,
  PrivateDetails details,
  PrivateDetailsActions actions,
) {
  final words = PrivateDetailsWords(
    details: details,
    actions: actions,
    kindsLines: grown.top ? 2 : 3,
  );
  final rows = PrivateDetailsRows(
    details: details,
    actions: actions,
    grid: grown.rowsInGrid,
  );
  final rowsRect = grown.rows;
  if (rowsRect == null) {
    return [
      (
        grown.words,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            words,
            const SizedBox(height: PrivateDetailsMetrics.wordsGap),
            rows,
          ],
        ),
      ),
    ];
  }
  return [(grown.words, words), (rowsRect, rows)];
}

/// The title, what it is about, and the one word to tap beside it.
class PrivateDetailsWords extends StatelessWidget {
  const PrivateDetailsWords({
    required this.details,
    required this.actions,
    required this.kindsLines,
    super.key,
  });

  final PrivateDetails details;
  final PrivateDetailsActions actions;

  /// The kinds wrap to this many lines, then end in an ellipsis.
  final int kindsLines;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final l10n = context.l10n;
    final check = details.check;
    final hidden = details.hidden;
    return Padding(
      padding: const EdgeInsets.only(
        left: MobileNotificationMetrics.actionHorizontalInset,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hidden
                        ? l10n.screenshotPreviewHidden(check.count)
                        : check.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShellText.base.copyWith(
                      fontSize: 17,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: colors.panelText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hidden
                        ? l10n.screenshotPreviewHiddenWhere
                        : check.kindsText,
                    maxLines: kindsLines,
                    overflow: TextOverflow.ellipsis,
                    style: ShellText.base.copyWith(
                      height: 1.3,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          // The word sits on the title's line; its 48 lp target reaches past
          // the column's corner, as the mock's.
          Transform.translate(
            offset: const Offset(4, -8),
            child: ScreenshotPreviewTextButton(
              label: hidden
                  ? l10n.screenshotPreviewUndo
                  : l10n.screenshotPreviewNotNow,
              onTap: hidden ? actions.onUndo : actions.onNotNow,
            ),
          ),
        ],
      ),
    );
  }
}

/// Hide, Review, Share, Delete (or, once hidden, Edit, Share, Delete); two
/// by two on a short screen.
class PrivateDetailsRows extends StatelessWidget {
  const PrivateDetailsRows({
    required this.details,
    required this.actions,
    required this.grid,
    super.key,
  });

  final PrivateDetails details;
  final PrivateDetailsActions actions;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onReview = actions.onReview;
    final onEdit = actions.onEdit;
    final onShare = actions.onShare;
    final rows = <Widget>[
      if (!details.hidden)
        ScreenshotPreviewHideRow(
          count: details.check.count,
          onTap: actions.onHide,
        ),
      if (!details.hidden && onReview != null)
        ScreenshotPreviewRow(
          icon: Icons.manage_search_rounded,
          label: l10n.screenshotPreviewReview,
          onTap: onReview,
        ),
      if (details.hidden && onEdit != null)
        ScreenshotPreviewRow(
          icon: Icons.edit_rounded,
          label: l10n.screenshotPreviewEdit,
          onTap: onEdit,
        ),
      if (onShare != null)
        ScreenshotPreviewRow(
          icon: Icons.share_rounded,
          label: l10n.screenshotPreviewShare,
          onTap: onShare,
        ),
      ScreenshotPreviewRow(
        icon: Icons.delete_outline_rounded,
        label: l10n.screenshotPreviewDelete,
        onTap: actions.onDelete,
      ),
    ];
    if (!grid) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows.length; i += 2)
          Row(
            children: [
              Expanded(child: rows[i]),
              Expanded(
                child: i + 1 < rows.length ? rows[i + 1] : const SizedBox(),
              ),
            ],
          ),
      ],
    );
  }
}

/// Hide N, the one filled row: the card's primary action.
///
/// PROVISIONAL: its look waits for the revised mock (Simon asked for Hide
/// to read as a security action). Every value of that look is in
/// [_HideLook]; change it there only.
class ScreenshotPreviewHideRow extends StatelessWidget {
  const ScreenshotPreviewHideRow({
    required this.count,
    required this.onTap,
    super.key,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final label = context.l10n.screenshotPreviewHide(count);
    final look = _HideLook.of(colors);
    return ScreenshotPreviewPressable(
      label: label,
      onTap: onTap,
      fill: look.fill,
      child: Row(
        children: [
          Icon(
            Icons.visibility_off_rounded,
            size: ScreenshotPreviewMetrics.rowIcon,
            color: look.ink,
          ),
          const SizedBox(width: MobileNotificationMetrics.contentGap),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ShellText.base.copyWith(
                fontSize: ScreenshotPreviewMetrics.labelFontSize,
                fontWeight: look.weight,
                color: look.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Hide's look, in one place (see [ScreenshotPreviewHideRow]). Today the
/// approved mock's: the control tier's fill, never the accent (the accent
/// marks a switch that is on), primary ink, medium weight.
class _HideLook {
  const _HideLook({
    required this.fill,
    required this.ink,
    required this.weight,
  });

  factory _HideLook.of(ShellColorScheme colors) => _HideLook(
    fill: colors.tileOff,
    ink: colors.panelText,
    weight: FontWeight.w500,
  );

  final Color fill;
  final Color ink;
  final FontWeight weight;
}
