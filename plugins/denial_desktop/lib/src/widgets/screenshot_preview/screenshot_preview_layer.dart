import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/surfaces.dart' show ShellScaleViewport;

import '../../state/phone_desk.dart';
import 'screenshot_preview_card.dart';
import 'screenshot_preview_controller.dart';
import 'screenshot_preview_parts.dart';
import 'screenshot_preview_plan.dart';
import 'screenshot_preview_slot.dart';
import 'screenshot_preview_state.dart';

/// The post-capture preview card, on the screen the capture came from: the
/// phone's bottom-left corner, or a desk's notification corner.
class ScreenshotPreviewLayer extends ConsumerWidget {
  const ScreenshotPreviewLayer({super.key, this.mobile = false});

  /// The mobile shell's copy; otherwise the desktop shell's.
  final bool mobile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = ref.watch(screenshotPreviewProvider);
    final capture = shownCapture(preview);
    if (capture == null) return const SizedBox.shrink();
    final part = ShellPart.of(context);
    final split = ref.watch(phoneDeskProvider);
    final active = ref.watch(activeShellPartProvider);
    if (!_showsHere(part, capture.monitorId, split, active)) {
      return const SizedBox.shrink();
    }
    return mobile
        ? _phone(context, ref, preview, capture, split)
        : _desk(context, ref, preview, capture, part);
  }

  /// A region shows where it was taken; a whole-screen capture shows in the
  /// part used last, as a banner does.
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

  Widget _phone(
    BuildContext context,
    WidgetRef ref,
    ScreenshotPreviewState preview,
    ScreenshotCapture capture,
    PhoneDeskLayout? split,
  ) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final layout = planScreenshotPreview(
      ScreenshotThumbnail.of(capture.pixelSize, capture.scale),
      ScreenshotPreviewPlace.phone(
        output: size,
        safeArea: ScreenshotPreviewInsets(
          left: padding.left,
          bottom: padding.bottom,
        ),
      ),
    );
    final shown = capture.shown.shift(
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
    ScreenshotCapture capture,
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
            .where((output) => output.monitorId == capture.monitorId)
            .firstOrNull ??
        display?.mainOutput;
    if (output == null) return const SizedBox.shrink();
    final shellScale = display?.shellScaleOf(output.monitorId) ?? 1.0;
    final rect = output.logicalRect;
    final size = rect.size / shellScale;
    final layout = planScreenshotPreview(
      ScreenshotThumbnail.of(capture.pixelSize, capture.scale),
      deskPreviewPlace(
        placement,
        size,
        region: regionOnOutput(capture, rect, shellScale),
      ),
    );
    final local = capture.shown.shift(-rect.topLeft);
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
    ScreenshotCapture capture,
    ScreenshotPreviewLayout layout,
    Size output,
    Rect shown,
  ) {
    final controller = ref.read(screenshotPreviewProvider.notifier);
    if (preview is ScreenshotPreviewDeleted) {
      return Positioned.fromRect(
        rect: layout.deleted,
        child: ShellInputRegion(
          debugLabel: 'Screenshot deleted',
          child: ScreenshotPreviewDeletedStrip(
            mobile: mobile,
            onUndo: () => unawaited(controller.undo()),
          ),
        ),
      );
    }
    final entry = preview is ScreenshotPreviewShown
        ? preview.entry
        : ScreenshotPreviewEntry.captured;
    final thumbnailOnOutput = layout.thumbnailSlot.shift(layout.card.topLeft);
    final editable = controller.editor != null;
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
            ScreenshotPreviewEntry.undone => thumbnailOnOutput,
          },
          output: output,
          leaving: preview is ScreenshotPreviewLeaving,
          onEdit: editable
              ? () => unawaited(
                  controller.edit(share: false, from: thumbnailOnOutput),
                )
              : null,
          onShare: editable
              ? () => unawaited(
                  controller.edit(share: true, from: thumbnailOnOutput),
                )
              : null,
          onDelete: () => unawaited(controller.delete()),
          onHold: controller.hold,
          onRelease: controller.release,
          onSwiped: controller.dismiss,
          onLeft: controller.left,
        ),
      ),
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
