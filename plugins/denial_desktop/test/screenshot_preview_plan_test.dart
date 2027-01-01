import 'dart:ui';

import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_plan.dart';
import 'package:test/test.dart';

/// The approved mock-up's sizes (DIRECTION.md §5): a portrait phone capture
/// makes a 182×168 card, a landscape or 16:10 desk capture 248×168.
void main() {
  ScreenshotPreviewLayout phone(Size capture, {double scale = 3}) =>
      planScreenshotPreview(
        ScreenshotThumbnail.of(capture * scale, scale),
        const ScreenshotPreviewPlace.phone(output: Size(405, 896)),
      );

  ScreenshotPreviewLayout desk({
    Rect? region,
    ScreenshotPreviewSide side = ScreenshotPreviewSide.right,
    ScreenshotPreviewEnd end = ScreenshotPreviewEnd.bottom,
  }) => planScreenshotPreview(
    ScreenshotThumbnail.of(const Size(2880, 1800), 2),
    ScreenshotPreviewPlace.desk(
      output: const Size(1440, 900),
      side: side,
      end: end,
      margin: 10,
      region: region,
    ),
  );

  group('card size', () {
    test('a portrait phone capture makes the mock-up card', () {
      final layout = phone(const Size(405, 896));
      expect(layout.card.size.width, closeTo(182.25, 0.01));
      expect(layout.card.size.height, 168);
      expect(layout.thumbnail.size.height, 120);
      expect(layout.thumbnail.fit, ScreenshotThumbnailFit.fill);
    });

    test('a landscape phone capture and a 16:10 desk capture', () {
      expect(phone(const Size(896, 405)).card.size, const Size(248, 168));
      expect(desk().card.size, const Size(248, 168));
    });

    test('the column of three 48 lp rows is centred beside the thumbnail', () {
      final layout = phone(const Size(405, 896));
      expect(layout.column.height, 144);
      expect(layout.column.width, 108);
      expect(layout.column.top, 12);
      expect(layout.column.left, closeTo(12 + 54.25 + 4, 0.01));
      expect(layout.thumbnailSlot.topLeft, const Offset(12, 24));
    });
  });

  group('thumbnail', () {
    test('a capture taller than 1:3 shows its top, at most 1:3', () {
      final tall = ScreenshotThumbnail.of(const Size(1216, 12000), 3);
      expect(tall.fit, ScreenshotThumbnailFit.top);
      expect(tall.size, const Size(40, 120));
      expect(tall.image.top, 0);
      expect(tall.image.height, greaterThan(120));

      final third = ScreenshotThumbnail.of(const Size(400, 1200), 1);
      expect(third.fit, ScreenshotThumbnailFit.fill);
      expect(third.size, const Size(40, 120));

      final belowThird = ScreenshotThumbnail.of(const Size(399, 1200), 1);
      expect(belowThird.fit, ScreenshotThumbnailFit.top);
    });

    test('a thinner capture keeps 40 lp and is letterboxed', () {
      final at = ScreenshotThumbnail.of(const Size(1200, 400), 1);
      expect(at.fit, ScreenshotThumbnailFit.fill);
      expect(at.size, const Size(120, 40));

      final thin = ScreenshotThumbnail.of(const Size(1200, 399), 1);
      expect(thin.fit, ScreenshotThumbnailFit.letterbox);
      expect(thin.size, const Size(120, 40));
      expect(thin.image.height, closeTo(39.9, 0.01));
      expect(thin.image.center, const Offset(60, 20));
    });

    test('a capture under half the slot shows boxed, at most 2x', () {
      // 60 lp long: 120 lp is exactly 2x, still a normal thumbnail.
      final half = ScreenshotThumbnail.of(const Size(180, 90), 3);
      expect(half.fit, ScreenshotThumbnailFit.fill);

      final tiny = ScreenshotThumbnail.of(const Size(120, 60), 3);
      expect(tiny.fit, ScreenshotThumbnailFit.boxed);
      expect(tiny.size, const Size(64, 64));
      // 40×20 lp at 1.6x fills the 64 lp box's width.
      expect(tiny.image, const Rect.fromLTWH(0, 16, 64, 32));

      final dot = ScreenshotThumbnail.of(const Size(30, 30), 3);
      expect(dot.image, const Rect.fromLTWH(22, 22, 20, 20));
    });
  });

  group('placement', () {
    test('the phone card sits 16 lp in and 16 lp above the gesture area', () {
      final layout = phone(const Size(405, 896));
      expect(layout.card.left, 16);
      expect(layout.card.bottom, 896 - 24 - 16);
      expect(layout.side, ScreenshotPreviewSide.left);
    });

    test('the phone card keeps clear of a safe area', () {
      final layout = planScreenshotPreview(
        ScreenshotThumbnail.of(const Size(2688, 1215), 3),
        const ScreenshotPreviewPlace.phone(
          output: Size(896, 405),
          safeArea: ScreenshotPreviewInsets(left: 30, bottom: 10),
        ),
      );
      expect(layout.card.left, 46);
      expect(layout.card.bottom, 405 - 10 - 24 - 16);
    });

    test('the desk card takes the notification corner and margin', () {
      final layout = desk();
      expect(layout.card.right, 1430);
      expect(layout.card.bottom, 890);
      expect(layout.side, ScreenshotPreviewSide.right);

      final top = desk(
        side: ScreenshotPreviewSide.left,
        end: ScreenshotPreviewEnd.top,
      );
      expect(top.card.topLeft, const Offset(10, 10));
    });

    test('a region under the card sends it to the other bottom corner', () {
      final card = desk().card;
      final touching = desk(region: Rect.fromLTWH(card.left + 1, 100, 50, 900));
      expect(touching.side, ScreenshotPreviewSide.left);
      expect(touching.card.left, 10);
      expect(touching.card.bottom, 890);

      final clear = desk(region: Rect.fromLTWH(card.left - 51, 100, 50, 900));
      expect(clear.side, ScreenshotPreviewSide.right);
    });

    test('"Screenshot deleted" keeps the card\'s bottom corner', () {
      final layout = desk();
      expect(layout.deleted.bottomRight, layout.card.bottomRight);
      expect(layout.deleted.size, const Size(260, 56));
      final left = phone(const Size(405, 896));
      expect(left.deleted.bottomLeft, left.card.bottomLeft);
    });
  });
}
