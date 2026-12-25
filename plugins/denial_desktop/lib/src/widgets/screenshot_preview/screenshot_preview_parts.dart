import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import '../mobile_ui_metrics.dart';
import 'recording_time.dart';
import 'screenshot_preview_plan.dart';
import 'screenshot_preview_surface.dart';

/// The capture in its slot: the subject of the card, and a tap on it is Edit.
class ScreenshotPreviewThumbnail extends StatelessWidget {
  const ScreenshotPreviewThumbnail({
    required this.bytes,
    required this.thumbnail,
    required this.radius,
    required this.widest,
    required this.pixelWidth,
    this.length,
    this.marks = const [],
    this.fillMarks = false,
    super.key,
  });

  /// The image; empty for a recording whose first frame could not be read,
  /// which shows the slot's fill and a camera.
  final Uint8List bytes;

  /// A recording's length, written on the lower start corner: it says the
  /// capture is a recording, and how long.
  final Duration? length;

  /// Private details found, as shares of the image: each is outlined in
  /// white over the pixelation it becomes (Markup's review look).
  final List<Rect> marks;

  /// The image under [marks] is the capture itself, not the hidden
  /// preview: each mark is filled so nothing private shows in the card.
  final bool fillMarks;
  final ScreenshotThumbnail thumbnail;
  final double radius;

  /// The widest the slot is drawn, in logical pixels: the thumbnail flies
  /// in from what was captured, larger than its slot.
  final double widest;

  /// The capture's own width, which decoding never exceeds.
  final double pixelWidth;

  @override
  Widget build(BuildContext context) {
    final slot = thumbnail.size;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final boxed = thumbnail.fit == ScreenshotThumbnailFit.boxed;
    final image = thumbnail.image;
    // Decoded at the largest size it is drawn, not the capture's.
    final grow = slot.width > 0 ? widest / slot.width : 1.0;
    final decodeWidth = (image.width * (grow < 1 ? 1 : grow) * pixelRatio)
        .ceil()
        .clamp(1, pixelWidth.ceil().clamp(1, 8192));
    final length = this.length;
    final picture = _picture(context, decodeWidth, boxed);
    return length == null
        ? picture
        : Stack(
            fit: StackFit.passthrough,
            children: [
              picture,
              PositionedDirectional(
                start: ScreenshotPreviewMetrics.lengthInset,
                bottom: ScreenshotPreviewMetrics.lengthInset,
                child: _RecordingLength(length),
              ),
            ],
          );
  }

  Widget _picture(BuildContext context, int decodeWidth, bool boxed) {
    final colors = context.shellColors;
    final slot = thumbnail.size;
    final image = thumbnail.image;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: DecoratedBox(
        // A control fill behind a boxed or letterboxed capture; the hairline
        // keeps a dark capture's edge on a dark card.
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: context.shellTheme.flowBorder(),
        ),
        child: ColoredBox(
          color: thumbnail.fit == ScreenshotThumbnailFit.fill
              ? ShellMediaColors.transparentDark
              : colors.surfaceContainer,
          child: FittedBox(
            fit: BoxFit.fill,
            alignment: Alignment.topLeft,
            clipBehavior: Clip.hardEdge,
            child: SizedBox.fromSize(
              size: slot,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned.fromRect(
                    rect: image,
                    child: bytes.isEmpty
                        ? ColoredBox(
                            color: colors.surfaceContainer,
                            child: ShellIcon(
                              Icons.videocam_rounded,
                              size: ScreenshotPreviewMetrics.rowIcon,
                              color: colors.textSecondary,
                            ),
                          )
                        : Image.memory(
                            bytes,
                            fit: BoxFit.fill,
                            cacheWidth: decodeWidth,
                            gaplessPlayback: true,
                            // A small capture shows its pixels, not a blur.
                            filterQuality: boxed
                                ? FilterQuality.none
                                : FilterQuality.medium,
                          ),
                  ),
                  if (marks.isNotEmpty)
                    Positioned.fromRect(
                      rect: image,
                      child: CustomPaint(
                        painter: _FindMarks(
                          marks,
                          fill: fillMarks ? colors.surfaceContainer : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A recording's length on its thumbnail: light figures on a scrim, as a
/// video's length is written on its poster.
class _RecordingLength extends StatelessWidget {
  const _RecordingLength(this.length);

  final Duration length;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ShellMediaColors.shadow,
        borderRadius: BorderRadius.circular(
          ScreenshotPreviewMetrics.lengthRadius,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          recordingTimeLabel(length),
          maxLines: 1,
          style: ShellText.base.copyWith(
            fontSize: ScreenshotPreviewMetrics.lengthFontSize,
            height: 1.2,
            color: ShellMediaColors.contrastLight,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// The finds' outlines: 2 lp white, outside each box, as Markup's review
/// draws a proposed redaction.
class _FindMarks extends CustomPainter {
  _FindMarks(this.marks, {this.fill});

  final List<Rect> marks;
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFFFFFFFF);
    final fill = this.fill;
    for (final mark in marks) {
      final box = Rect.fromLTWH(
        mark.left * size.width,
        mark.top * size.height,
        mark.width * size.width,
        mark.height * size.height,
      );
      if (fill != null) canvas.drawRect(box, Paint()..color = fill);
      canvas.drawRect(box.inflate(1), outline);
    }
  }

  @override
  bool shouldRepaint(_FindMarks old) => old.marks != marks || old.fill != fill;
}

/// What a finger or a pointer presses on the card: the fill the phone
/// card's own buttons take, on the corners of a notification's action.
class ScreenshotPreviewPressable extends StatefulWidget {
  const ScreenshotPreviewPressable({
    required this.label,
    required this.onTap,
    required this.child,
    this.fill,
    this.pressedFill,
    this.height = ScreenshotPreviewMetrics.rowHeight,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  /// Its fill at rest; null for none (only pressed or under the pointer).
  final Color? fill;

  /// Its fill pressed or under the pointer; null for the control tier's.
  final Color? pressedFill;

  final double height;

  @override
  State<ScreenshotPreviewPressable> createState() =>
      _ScreenshotPreviewPressableState();
}

class _ScreenshotPreviewPressableState
    extends State<ScreenshotPreviewPressable> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final theme = context.shellTheme;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: Container(
            height: widget.height,
            constraints: const BoxConstraints(
              minWidth: MobileNotificationMetrics.actionMinimumWidth,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: MobileNotificationMetrics.actionHorizontalInset,
            ),
            decoration: BoxDecoration(
              color: _pressed || _hovered
                  ? widget.pressedFill ?? colors.surfaceContainerHighest
                  : widget.fill,
              borderRadius: theme.borderRadius(
                MobileNotificationMetrics.actionRadius,
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// One of Edit, Share and Delete: a row as tall as a notification's action,
/// an icon in the secondary ink and a label. Nothing is filled until it is
/// pressed or under the pointer.
///
/// Delete takes the capture at one tap, so nothing here is drawn from a theme
/// package's files, and the colours are the theme's checked ones: no action
/// can look like the one beside it.
class ScreenshotPreviewRow extends StatelessWidget {
  const ScreenshotPreviewRow({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    assert(
      ScreenshotPreviewMetrics.rowHeight ==
          MobileNotificationMetrics.actionHeight,
    );
    return ShellTrustedControls(child: Builder(builder: _build));
  }

  Widget _build(BuildContext context) {
    final colors = context.shellColors;
    return ScreenshotPreviewPressable(
      label: label,
      onTap: onTap,
      child: Row(
        children: [
          ShellBuiltInIcon(
            icon,
            size: ScreenshotPreviewMetrics.rowIcon,
            color: colors.textSecondary,
          ),
          const SizedBox(width: MobileNotificationMetrics.contentGap),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ShellText.base.copyWith(
                fontSize: ScreenshotPreviewMetrics.labelFontSize,
                color: colors.panelText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Edit, Share and Delete; without the editor, Delete alone.
class ScreenshotPreviewActions extends StatelessWidget {
  const ScreenshotPreviewActions({
    required this.onEdit,
    required this.onShare,
    required this.onDelete,
    super.key,
  });

  /// Null when the editor is not installed: Edit and Share are absent.
  final VoidCallback? onEdit;
  final VoidCallback? onShare;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onEdit = this.onEdit;
    final onShare = this.onShare;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onEdit != null)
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
          onTap: onDelete,
        ),
      ],
    );
  }
}

/// One line where the card was: "Screenshot deleted" with Undo, or what
/// went wrong, without. Undo is the only way back, so it is guarded as the
/// rows are.
class ScreenshotPreviewDeletedStrip extends StatelessWidget {
  const ScreenshotPreviewDeletedStrip({
    required this.mobile,
    required this.message,
    required this.onUndo,
    super.key,
  });

  /// On the phone's screen: the surface is the phone banner's.
  final bool mobile;
  final String message;

  /// Null for a line that only says something.
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) =>
      ShellTrustedControls(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final colors = context.shellColors;
    final l10n = context.l10n;
    final onUndo = this.onUndo;
    return ScreenshotPreviewSurface(
      mobile: mobile,
      child: Padding(
        // The text keeps a notification's inset; Undo sits as far from the
        // strip's end as the rows from the card's.
        padding: const EdgeInsets.only(
          left: MobileNotificationMetrics.horizontalContentInset,
          right: ScreenshotPreviewMetrics.columnEndPadding,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ShellText.base.copyWith(color: colors.panelText),
              ),
            ),
            if (onUndo != null) ...[
              const SizedBox(width: MobileNotificationMetrics.contentGap),
              ScreenshotPreviewTextButton(
                label: l10n.screenshotPreviewUndo,
                onTap: onUndo,
                // The one Undo is the accent's, where a theme keeps the accent
                // for such things.
                color: context.shellTokens.states.accentFills
                    ? null
                    : context.shellTheme.accentInk,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A word to tap on the card: Undo, Not now. Card-title weight, no fill
/// until pressed.
class ScreenshotPreviewTextButton extends StatelessWidget {
  const ScreenshotPreviewTextButton({
    required this.label,
    required this.onTap,
    this.color,
    super.key,
  });

  final String label;
  final VoidCallback onTap;

  /// Its label's ink; null for the panel's.
  final Color? color;

  /// Its label's look, and the press target around it: a notification
  /// action's inset and minimum width.
  static TextStyle style(BuildContext context, Color color) => context
      .textRoles
      .cardTitle
      .copyWith(fontSize: ShellText.base.fontSize, color: color);
  static const double inset = MobileNotificationMetrics.actionHorizontalInset;
  static const double minimumWidth =
      MobileNotificationMetrics.actionMinimumWidth;

  @override
  Widget build(BuildContext context) => ScreenshotPreviewPressable(
    label: label,
    onTap: onTap,
    child: Center(
      widthFactor: 1,
      child: Text(
        label,
        style: style(context, color ?? context.shellColors.panelText),
      ),
    ),
  );
}
