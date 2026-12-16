import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../notification_banner.dart' show mobileCardDecoration;
import 'screenshot_preview_plan.dart';

/// The card's surface: the phone card's fill and edge, which follow the
/// theme and its transparency mode.
BoxDecoration screenshotPreviewDecoration(BuildContext context) =>
    mobileCardDecoration(
      context,
      BorderRadius.circular(context.shellTheme.panelRadius),
    );

/// The capture in its slot: the subject of the card, and a tap on it is Edit.
class ScreenshotPreviewThumbnail extends StatelessWidget {
  const ScreenshotPreviewThumbnail({
    required this.bytes,
    required this.thumbnail,
    required this.radius,
    required this.widest,
    required this.pixelWidth,
    super.key,
  });

  final Uint8List bytes;
  final ScreenshotThumbnail thumbnail;
  final double radius;

  /// The widest the slot is drawn, in logical pixels: the thumbnail flies
  /// in from what was captured, larger than its slot.
  final double widest;

  /// The capture's own width, which decoding never exceeds.
  final double pixelWidth;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final slot = thumbnail.size;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final boxed = thumbnail.fit == ScreenshotThumbnailFit.boxed;
    final image = thumbnail.image;
    // Decoded at the largest size it is drawn, not the capture's.
    final grow = slot.width > 0 ? widest / slot.width : 1.0;
    final decodeWidth = (image.width * (grow < 1 ? 1 : grow) * pixelRatio)
        .ceil()
        .clamp(1, pixelWidth.ceil().clamp(1, 8192));
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: DecoratedBox(
        // A control fill behind a boxed or letterboxed capture; the hairline
        // keeps a dark capture's edge on a dark card.
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: colors.panelText.withValues(alpha: 0.1),
            width: 0.5,
          ),
        ),
        child: ColoredBox(
          color: thumbnail.fit == ScreenshotThumbnailFit.fill
              ? const Color(0x00000000)
              : colors.panelText.withValues(alpha: 0.08),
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
                    child: Image.memory(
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of Edit, Share and Delete: a 48 lp row, an icon in the secondary
/// ink and a label. Nothing is filled until it is pressed.
class ScreenshotPreviewRow extends StatefulWidget {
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
  State<ScreenshotPreviewRow> createState() => _ScreenshotPreviewRowState();
}

class _ScreenshotPreviewRowState extends State<ScreenshotPreviewRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final theme = context.shellTheme;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: Container(
          height: ScreenshotPreviewMetrics.rowHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _pressed ? colors.surfaceContainerHighest : null,
            borderRadius: BorderRadius.circular(theme.scaledRadius(10)),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 20, color: colors.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: colors.panelText),
                ),
              ),
            ],
          ),
        ),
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
            icon: Icons.edit_outlined,
            label: l10n.screenshotPreviewEdit,
            onTap: onEdit,
          ),
        if (onShare != null)
          ScreenshotPreviewRow(
            icon: Icons.share_outlined,
            label: l10n.screenshotPreviewShare,
            onTap: onShare,
          ),
        ScreenshotPreviewRow(
          icon: Icons.delete_outline,
          label: l10n.screenshotPreviewDelete,
          onTap: onDelete,
        ),
      ],
    );
  }
}

/// "Screenshot deleted" with Undo, where the card was.
class ScreenshotPreviewDeletedStrip extends StatelessWidget {
  const ScreenshotPreviewDeletedStrip({required this.onUndo, super.key});

  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: screenshotPreviewDecoration(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.screenshotPreviewDeleted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: colors.panelText),
              ),
            ),
            Semantics(
              button: true,
              label: l10n.screenshotPreviewUndo,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onUndo,
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        l10n.screenshotPreviewUndo,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.panelText,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
