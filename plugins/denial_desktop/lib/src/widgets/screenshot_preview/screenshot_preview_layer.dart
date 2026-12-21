import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/surfaces.dart' show ShellScaleViewport;

import '../../state/phone_desk.dart';
import 'private_details_card.dart';
import 'private_details_plan.dart';
import 'screenshot_preview_card.dart';
import 'screenshot_preview_controller.dart';
import 'screenshot_preview_parts.dart';
import 'screenshot_preview_plan.dart';
import 'screenshot_preview_slot.dart';
import 'screenshot_preview_state.dart';

/// The preview card of a screenshot or a screen recording, on the screen
/// the capture came from: the phone's bottom-left corner, or a desk's
/// notification corner. A line that says what went wrong takes the same
/// place.
class ScreenshotPreviewLayer extends ConsumerWidget {
  const ScreenshotPreviewLayer({super.key, this.mobile = false});

  /// The mobile shell's copy; otherwise the desktop shell's.
  final bool mobile;

  /// What the place of a line without a capture is planned from: only the
  /// card's corner matters to it.
  static final ScreenshotThumbnail _noThumbnail = ScreenshotThumbnail.of(
    const Size(9, 16),
    1,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = ref.watch(screenshotPreviewProvider);
    final capture = shownCapture(preview);
    if (capture == null && preview is! ScreenshotPreviewNoticed) {
      return const SizedBox.shrink();
    }
    final part = ShellPart.of(context);
    final split = ref.watch(phoneDeskProvider);
    final active = ref.watch(activeShellPartProvider);
    if (!_showsHere(part, capture?.monitorId, split, active)) {
      return const SizedBox.shrink();
    }
    return mobile
        ? _phone(context, ref, preview, capture, split)
        : _desk(context, ref, preview, capture, part);
  }

  /// A region shows where it was taken; a whole-screen capture, a recording
  /// and a line show in the part used last, as a banner does.
  static bool _showsHere(
    ShellPart part,
    int? monitorId,
    PhoneDeskLayout? split,
    ShellPart active,
  ) {
    if (part == ShellPart.whole || split == null) return true;
    if (monitorId == null) return part == active;
    return part == ShellPart.phone
        ? split.phone.monitorId == monitorId
        : split.isDeskMonitor(monitorId);
  }

  static ScreenshotThumbnail _thumbnailOf(ScreenshotCapture? capture) =>
      capture == null
      ? _noThumbnail
      : ScreenshotThumbnail.of(capture.pixelSize, capture.scale);

  Widget _phone(
    BuildContext context,
    WidgetRef ref,
    ScreenshotPreviewState preview,
    ScreenshotCapture? capture,
    PhoneDeskLayout? split,
  ) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final layout = _plan(
      context,
      capture,
      ScreenshotPreviewPlace.phone(
        output: size,
        safeArea: ScreenshotPreviewInsets(
          left: padding.left,
          bottom: padding.bottom,
        ),
      ),
    );
    final shown = (capture?.shown ?? Rect.zero).shift(
      -(split?.phoneRect.topLeft ?? Offset.zero),
    );
    return Stack(
      fit: StackFit.expand,
      children: [_placed(context, ref, preview, capture, layout, size, shown)],
    );
  }

  Widget _desk(
    BuildContext context,
    WidgetRef ref,
    ScreenshotPreviewState preview,
    ScreenshotCapture? capture,
    ShellPart part,
  ) {
    final display = ref.watch(sceneDisplayLayoutProvider(part));
    final placement = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.overlays.notifications,
      ),
    );
    final outputs = display?.outputs ?? const <DisplayOutput>[];
    final output =
        outputs
            .where((output) => output.monitorId == capture?.monitorId)
            .firstOrNull ??
        display?.mainOutput;
    if (output == null) return const SizedBox.shrink();
    final shellScale = display?.shellScaleOf(output.monitorId) ?? 1.0;
    final rect = output.logicalRect;
    final size = rect.size / shellScale;
    final layout = _plan(
      context,
      capture,
      deskPreviewPlace(
        placement,
        size,
        region: capture == null
            ? null
            : regionOnOutput(capture, rect, shellScale),
      ),
    );
    final local = (capture?.shown ?? Rect.zero).shift(-rect.topLeft);
    final shown = Rect.fromLTRB(
      local.left / shellScale,
      local.top / shellScale,
      local.right / shellScale,
      local.bottom / shellScale,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fromRect(
          rect: rect,
          child: ShellScaleViewport(
            scale: shellScale,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _placed(context, ref, preview, capture, layout, size, shown),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _placed(
    BuildContext context,
    WidgetRef ref,
    ScreenshotPreviewState preview,
    ScreenshotCapture? capture,
    ScreenshotPreviewLayout layout,
    Size output,
    Rect shown,
  ) {
    final controller = ref.read(screenshotPreviewProvider.notifier);
    final l10n = context.l10n;
    if (preview is ScreenshotPreviewNoticed) {
      return _strip(
        layout,
        label: 'Capture notice',
        message: switch (preview.notice) {
          PreviewNotice.recordingFailed => l10n.recordingPreviewFailed,
          PreviewNotice.editorFailed => l10n.capturePreviewEditorFailed,
        },
      );
    }
    if (capture == null) return const SizedBox.shrink();
    if (preview is ScreenshotPreviewDeleted) {
      return _strip(
        layout,
        label: 'Screenshot deleted',
        message: switch (capture.kind) {
          CaptureKind.screenshot => l10n.screenshotPreviewDeleted,
          CaptureKind.recording => l10n.recordingPreviewDeleted,
        },
        onUndo: () => unawaited(controller.undo()),
      );
    }
    final entry = preview is ScreenshotPreviewShown
        ? preview.entry
        : ScreenshotPreviewEntry.captured;
    final thumbnailOnOutput = layout.thumbnailSlot.shift(layout.card.topLeft);
    final editable = controller.editorFor(capture) != null;
    final VoidCallback? onEdit = editable
        ? () =>
              unawaited(controller.edit(share: false, from: thumbnailOnOutput))
        : null;
    final VoidCallback? onShare = editable
        ? () => unawaited(controller.edit(share: true, from: thumbnailOnOutput))
        : null;
    void onDelete() => unawaited(controller.delete());
    final details = capture.privateDetails;
    final grown = layout.grown;
    final parts = details != null && grown != null
        ? privateDetailsParts(
            grown,
            details,
            PrivateDetailsActions(
              onHide: () => unawaited(controller.hide()),
              onUndo: () => unawaited(controller.unhide()),
              onNotNow: controller.dismiss,
              // Review opens the editor, whose Redact shows the finds.
              onReview: onEdit,
              onEdit: onEdit,
              onShare: onShare,
              onDelete: onDelete,
            ),
          )
        : [
            (
              layout.column,
              ScreenshotPreviewActions(
                onEdit: onEdit,
                onShare: onShare,
                onDelete: onDelete,
              ),
            ),
          ];
    return Positioned.fromRect(
      rect: layout.card,
      child: ShellInputRegion(
        debugLabel: 'Screenshot preview',
        // Handing off to the editor: the card only marks where its image
        // grows from.
        active: preview is! ScreenshotPreviewEditing,
        child: ScreenshotPreviewCard(
          // A new capture, or the same one edited, enters afresh.
          key: ValueKey<int>(capture.serial),
          capture: capture,
          layout: layout,
          mobile: mobile,
          from: switch (entry) {
            ScreenshotPreviewEntry.captured => shown,
            ScreenshotPreviewEntry.edited => _screenFit(capture, output),
            ScreenshotPreviewEntry.undone ||
            ScreenshotPreviewEntry.slid => thumbnailOnOutput,
          },
          slides: entry == ScreenshotPreviewEntry.slid,
          output: output,
          leaving: preview is ScreenshotPreviewLeaving,
          parts: parts,
          onEdit: onEdit,
          onHold: controller.hold,
          onRelease: controller.release,
          onSwiped: controller.dismiss,
          onLeft: controller.left,
        ),
      ),
    );
  }

  Widget _strip(
    ScreenshotPreviewLayout layout, {
    required String label,
    required String message,
    VoidCallback? onUndo,
  }) => Positioned.fromRect(
    rect: layout.deleted,
    child: ShellInputRegion(
      debugLabel: label,
      child: ScreenshotPreviewDeletedStrip(
        mobile: mobile,
        message: message,
        onUndo: onUndo,
      ),
    ),
  );

  /// Today's card, or the grown one when private details were found. The
  /// grown card is planned twice: once for the words' width, then with
  /// their measured height.
  static ScreenshotPreviewLayout _plan(
    BuildContext context,
    ScreenshotCapture? capture,
    ScreenshotPreviewPlace place,
  ) {
    final details = capture?.privateDetails;
    if (capture == null || details == null) {
      return planScreenshotPreview(_thumbnailOf(capture), place);
    }
    final scale = capture.scale;
    final logical =
        capture.pixelSize / (scale.isFinite && scale > 0 ? scale : 1);
    final first = planPrivateDetails(logical, place, hidden: details.hidden);
    final grown = first.grown!;
    final words = PrivateDetailsWords.measure(
      context,
      details,
      width: grown.words.width,
      kindsLines: PrivateDetailsWords.kindsLinesFor(top: grown.top),
    );
    return planPrivateDetails(
      logical,
      place,
      hidden: details.hidden,
      wordsHeight: words,
    );
  }

  /// The edited image fitted to the screen and centred, where the closing
  /// editor showed it, near enough.
  static Rect _screenFit(ScreenshotCapture capture, Size output) {
    final image = capture.pixelSize / capture.scale;
    final fit = [
      1.0,
      output.width / image.width,
      output.height / image.height,
    ].reduce((a, b) => a < b ? a : b);
    return Rect.fromCenter(
      center: output.center(Offset.zero),
      width: image.width * fit,
      height: image.height * fit,
    );
  }
}
