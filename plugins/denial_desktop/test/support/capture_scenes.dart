// The card of a screenshot or a recording that was just taken.
import 'dart:typed_data';

import 'package:denial_desktop/src/widgets/screenshot_preview/private_details.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/private_details_card.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_parts.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_plan.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_surface.dart';
import 'package:flutter/widgets.dart';

import 'surface_scenes.dart';

/// [children] on the card's own surface.
SurfaceScene captureCard(String name, List<Widget> children) => (
  name: name,
  overrides: () => const [],
  then: null,
  build: (size, props) => Center(
    child: SizedBox(
      width: 320,
      child: Stack(
        children: [
          const Positioned.fill(child: ScreenshotPreviewSurface(mobile: true)),
          Column(mainAxisSize: MainAxisSize.min, children: children),
        ],
      ),
    ),
  ),
);

/// A recording with no first frame, what can be done with it, and the line
/// that is left when it is deleted.
final captureScene = captureCard('capture', [
  ScreenshotPreviewThumbnail(
    bytes: Uint8List(0),
    thumbnail: const ScreenshotThumbnail(
      size: Size(96, 160),
      image: Rect.fromLTWH(0, 0, 96, 160),
      fit: ScreenshotThumbnailFit.fill,
    ),
    radius: 12,
    widest: 96,
    pixelWidth: 1216,
    length: const Duration(seconds: 65),
  ),
  ScreenshotPreviewActions(onEdit: () {}, onShare: () {}, onDelete: () {}),
  ScreenshotPreviewDeletedStrip(
    mobile: true,
    message: 'Recording deleted',
    onUndo: () {},
  ),
]);

/// What can be done with a screenshot that shows private details, before
/// and after they are hidden.
SurfaceScene privateCaptureScene({required bool hidden}) {
  final details = PrivateDetails(
    PrivateDetailsCheck.parse(
      '{"v":1,"command":"check","status":"found",'
      '"context":"screenshot","path":"/home/user/Screenshot.png",'
      '"width":100,"height":200,"count":1,"title":"1 private detail",'
      '"kinds_text":"Email","finds":[{"kind":"email","label":"Email",'
      '"boxes":[{"x":10,"y":10,"w":50,"h":10}]}],'
      '"route":"test","read_by":"test",'
      '"timing":{"total_ms":1,"read_ms":1},"preview":null,"skip":null}',
    )!,
    preview: null,
    hidden: hidden,
  );
  final actions = PrivateDetailsActions(
    onHide: () {},
    onUndo: () {},
    onNotNow: () {},
    onReview: () {},
    onEdit: () {},
    onShare: () {},
    onDelete: () {},
  );
  return captureCard('private', [
    PrivateDetailsWords(details: details, actions: actions, kindsLines: 3),
    PrivateDetailsRows(details: details, actions: actions, grid: false),
    if (!hidden)
      PrivateDetailsHideButton(
        count: details.check.count,
        onTap: actions.onHide,
      ),
  ]);
}
