import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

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

/// The caution tone: the shell's `performanceWarning` ("take care"; the
/// lock screen and wallpaper search use it too). It marks private details
/// that are exposed now, never a thing done: once hidden, the card is
/// neutral. No new colour.
abstract final class PrivateDetailsTone {
  static Color of(ShellColorScheme colors) => colors.performanceWarning;

  /// The tone as a button's fill at rest and pressed, when it stays and only
  /// its ink dims a little, and an ink that reads on both: the card's own
  /// dark on the dark scheme's amber, white on the light scheme's dark amber,
  /// and another where a theme's tone is neither.
  static ({Color rest, Color pressed, Color ink}) button(ShellThemeData theme) {
    final colors = theme.colors;
    final rest = of(colors);
    final faded = rest.withValues(alpha: 0.85);
    final pressed = theme.isPlain
        ? faded
        : Color.alphaBlend(faded, colors.panelBackground.withValues(alpha: 1));
    final own = colors.brightness == Brightness.dark
        ? colors.panelBackground.withValues(alpha: 1)
        : const Color(0xFFFFFFFF);
    return (
      rest: rest,
      pressed: pressed,
      ink: theme.fadedInk(own, 1, [rest.withValues(alpha: 1), pressed]),
    );
  }
}

/// The grown card's parts in [grown]'s rects: "3 private details" (the
/// caution tone, a shield) with the kinds and Not now, then Review, Share,
/// Delete, and under all of it the full-width Hide button; once hidden,
/// "3 details hidden" with Undo, then Edit, Share, Delete, and no button.
List<(Rect, Widget)> privateDetailsParts(
  ScreenshotPreviewGrown grown,
  PrivateDetails details,
  PrivateDetailsActions actions,
) {
  final words = PrivateDetailsWords(
    details: details,
    actions: actions,
    kindsLines: PrivateDetailsWords.kindsLinesFor(top: grown.top),
  );
  final rows = PrivateDetailsRows(
    details: details,
    actions: actions,
    grid: grown.rowsInGrid,
  );
  final hide = grown.hide;
  final rowsRect = grown.rows;
  return [
    if (rowsRect == null)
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
      )
    else ...[
      (grown.words, words),
      (rowsRect, rows),
    ],
    if (hide != null && !details.hidden)
      (
        hide,
        PrivateDetailsHideButton(
          count: details.check.count,
          onTap: actions.onHide,
        ),
      ),
  ];
}

/// The title, what it is about, and the one word to tap beside it. As with
/// the rows, nothing of it is from a theme package's files: a blank shield or
/// a "Not now" that says "Hide" would tell of private details wrongly.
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

  /// The shield beside the title, and the space after it.
  static const double shieldSize = 22;
  static const double shieldGap = 8;

  /// The title wraps to two lines at most, then ends in an ellipsis.
  static const int titleLines = 2;

  /// The kinds' lines at most, beside the thumbnail or across the top:
  /// the words are measured, so they take the height they need.
  static int kindsLinesFor({required bool top}) => 3;

  static const double _textTop = 4;
  static const double _titleGap = 2;
  static const double _beforeWord = 4;

  static String _title(BuildContext context, PrivateDetails details) =>
      details.hidden
      ? context.l10n.screenshotPreviewHidden(details.check.count)
      : details.check.title;

  static String _kinds(BuildContext context, PrivateDetails details) =>
      details.hidden
      ? context.l10n.screenshotPreviewHiddenWhere
      : details.check.kindsText;

  static String _word(BuildContext context, PrivateDetails details) =>
      details.hidden
      ? context.l10n.screenshotPreviewUndo
      : context.l10n.screenshotPreviewNotNow;

  static TextStyle _titleStyle(Color color) => ShellText.base.copyWith(
    fontSize: 17,
    height: 1.25,
    fontWeight: FontWeight.w500,
    color: color,
  );

  static TextStyle _kindsStyle(Color color) =>
      ShellText.base.copyWith(height: 1.3, color: color);

  static double _lead(bool hidden) =>
      hidden ? 12 : shieldGap + shieldSize + shieldGap;

  /// How tall the words lay out in [width]: the plan gives them this much,
  /// so a title or kinds that wrap make the card taller instead of being cut.
  static double measure(
    BuildContext context,
    PrivateDetails details, {
    required double width,
    required int kindsLines,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    // As they are drawn, below ShellTrustedControls.
    final style = ShellTrustedControls.textOf(
      context,
      DefaultTextStyle.of(context).style,
    );
    final roles = context.shellTheme.trusted.tokens.type.roles;
    TextPainter painter(String text, TextStyle textStyle, int lines) =>
        TextPainter(
          text: TextSpan(text: text, style: style.merge(textStyle)),
          textDirection: direction,
          textScaler: scaler,
          maxLines: lines,
          ellipsis: '…',
        );
    final word = painter(
      _word(context, details),
      ScreenshotPreviewTextButton.style(roles, const Color(0xFF000000)),
      1,
    )..layout();
    final wordWidth = (word.width + 2 * ScreenshotPreviewTextButton.inset)
        .clamp(ScreenshotPreviewTextButton.minimumWidth, double.infinity);
    final text = (width - _lead(details.hidden) - _beforeWord - wordWidth)
        .clamp(1.0, double.infinity)
        .toDouble();
    final title = painter(
      _title(context, details),
      _titleStyle(const Color(0xFF000000)),
      titleLines,
    )..layout(maxWidth: text);
    final kinds = painter(
      _kinds(context, details),
      _kindsStyle(const Color(0xFF000000)),
      kindsLines,
    )..layout(maxWidth: text);
    final height = _textTop + title.height + _titleGap + kinds.height;
    for (final p in [word, title, kinds]) {
      p.dispose();
    }
    return height.ceilToDouble();
  }

  @override
  Widget build(BuildContext context) =>
      ShellTrustedControls(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final colors = context.shellColors;
    final hidden = details.hidden;
    final tone = PrivateDetailsTone.of(colors);
    return Padding(
      padding: EdgeInsets.only(left: hidden ? 12 : shieldGap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!hidden) ...[
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: ShellBuiltInIcon(
                Icons.gpp_maybe_outlined,
                size: shieldSize,
                color: tone,
              ),
            ),
            const SizedBox(width: shieldGap),
          ],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: _textTop),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title(context, details),
                    maxLines: titleLines,
                    overflow: TextOverflow.ellipsis,
                    style: _titleStyle(hidden ? colors.panelText : tone),
                  ),
                  const SizedBox(height: _titleGap),
                  Text(
                    _kinds(context, details),
                    maxLines: kindsLines,
                    overflow: TextOverflow.ellipsis,
                    style: _kindsStyle(colors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: _beforeWord),
          // The word sits on the title's line; its 48 lp target reaches past
          // the column's corner, as the mock's.
          Transform.translate(
            offset: const Offset(4, -8),
            child: ScreenshotPreviewTextButton(
              label: _word(context, details),
              onTap: hidden ? actions.onUndo : actions.onNotNow,
            ),
          ),
        ],
      ),
    );
  }
}

/// Review, Share, Delete (or, once hidden, Edit, Share, Delete), stacked;
/// side by side on a short screen.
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
    return Row(children: [for (final row in rows) Expanded(child: row)]);
  }
}

/// "Hide 3 details": the card's primary action, a full-width button in the
/// caution tone, set apart under the rest (round 2 of the mock, option 1).
class PrivateDetailsHideButton extends StatelessWidget {
  const PrivateDetailsHideButton({
    required this.count,
    required this.onTap,
    super.key,
  });

  final int count;
  final VoidCallback onTap;

  static const double iconSize = 22;
  static const double iconGap = 10;
  static const double fontSize = 17;

  @override
  Widget build(BuildContext context) =>
      ShellTrustedControls(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final label = context.l10n.screenshotPreviewHide(count);
    final (:rest, :pressed, :ink) = PrivateDetailsTone.button(
      context.shellTheme,
    );
    return ScreenshotPreviewPressable(
      label: label,
      onTap: onTap,
      fill: rest,
      pressedFill: pressed,
      height: PrivateDetailsMetrics.hideHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ShellBuiltInIcon(
            Icons.visibility_off_outlined,
            size: iconSize,
            color: ink,
          ),
          const SizedBox(width: iconGap),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ShellText.base.copyWith(
                fontSize: fontSize,
                fontWeight: context.nameWeight(FontWeight.w600),
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
