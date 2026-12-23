// Every surface that floats casts the theme's shadow, in the pixels drawn:
// right from its edge, and with nothing above it that clips the shadow away,
// as a blur's, a Material's or a snapshot's own clip would.
import 'dart:math';
import 'dart:typed_data';

import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/desk_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

ShellDesignTokens _tokens(double alpha) => ShellDesignTokens(
  id: 'shadow',
  surfaces: ShellSurfaces.opaque,
  home: const ShellHomeTokens(
    folder: ShellFolderTokens(fill: ShellFolderFill.panel),
  ),
  elevation: ShellElevationTokens(
    shadow: ShellByInput.both(
      ShellElevationShadow(offset: const Offset(0, 9), blur: 30, alpha: alpha),
    ),
  ),
);

/// The surfaces on screen that cast a theme's shadow, as they are drawn.
List<Rect> _casting() {
  bool themed(List<BoxShadow>? shadows) =>
      shadows?.any((shadow) => shadow is ShellSurfaceShadow) ?? false;
  final found = <Rect>[];
  for (final element in find.byWidgetPredicate((_) => true).evaluate()) {
    switch (element.widget) {
      case DecoratedBox(:final ShellSurfaceDecoration decoration)
          when themed(decoration.boxShadow):
        found.add(rectOf(element));
      case RetainedWindowMotion(:final shadows, :final end)
          when themed(shadows):
        final box = element.renderObject! as RenderBox;
        found.add(MatrixUtils.transformRect(box.getTransformTo(null), end));
      case CustomPaint(:final painter?)
          when '${painter.runtimeType}' == '_VolumeShadowPainter' &&
              themed((painter as dynamic).shadows as List<BoxShadow>?):
        // Its spring moves it a little for a while yet.
        final hud = painter as dynamic;
        found.add(hud.motion.capsule(hud.rest, 608.0) as Rect);
      case Material(:final shape?)
          when '${shape.runtimeType}' == '_TrayMenuShape':
        found.add(rectOf(element));
    }
  }
  return found;
}

Future<(ByteData, List<Rect>)> _draw(
  WidgetTester tester,
  SurfaceScene scene,
  Size size,
  double alpha,
) async {
  debugDisableShadows = false;
  try {
    await pumpSurface(
      tester,
      scene,
      size,
      _tokens(alpha),
      colors: ShellColorScheme.light,
      backdrop: const Color(0xffe8e4dc),
    );
    final rects = _casting();
    final board = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(surfaceBoard),
    );
    final bytes = (await tester.runAsync(() async {
      final image = await board.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!;
    }))!;
    while (tester.takeException() != null) {}
    await settleSurface(tester);
    while (tester.takeException() != null) {}
    return (bytes, rects);
  } finally {
    debugDisableShadows = true;
  }
}

void main() {
  const phone = Size(608, 1344);
  final scenes = [
    for (final (:scene, :size) in deskScenes)
      // The list of outputs opens inside the dashboard.
      if (scene.name != 'audio-outputs') (scene, size),
    for (final (:scene, :size) in floatingScenes) (scene, size),
    for (final scene in surfaceScenes)
      if (const {
        'banner',
        'home-hold',
        'drawer-hold',
        'folder',
        'editor',
      }.contains(scene.name))
        (scene, phone),
    (pinScene(password: true, wallpaper: const Color(0xffe8e4dc)), phone),
  ];
  for (final (scene, size) in scenes) {
    // Drawn on its own: a scene's mouse stays where its test left it.
    late ByteData bare;
    testWidgets('${scene.name} without a shadow', (tester) async {
      (bare, _) = await _draw(tester, scene, size, 0);
    });

    testWidgets('${scene.name} casts its shadow', (tester) async {
      final (lit, rects) = await _draw(tester, scene, size, 0.6);
      expect(rects, isNotEmpty);
      int at(ByteData bytes, Offset point) => bytes.getUint8(
        (point.dy.floor() * size.width.toInt() + point.dx.floor()) * 4,
      );
      // Nothing of it on the surface's own rows, which it is no part of.
      for (final rect in rects) {
        final own = rect.deflate(1);
        final corner = min(60, rect.shortestSide / 2);
        final others = [
          for (final other in rects)
            if (other != rect)
              shadowReach(other, const [
                ShellSurfaceShadow(offset: Offset(0, 9), blurRadius: 30),
              ]),
        ];
        for (var y = own.top.ceilToDouble(); y < own.bottom; y++) {
          for (var x = own.left.ceilToDouble(); x < own.right; x++) {
            final point = Offset(x, y);
            if (!(Offset.zero & size).contains(point)) continue;
            // A round corner is outside it.
            if ((x - rect.center.dx).abs() > rect.width / 2 - corner &&
                (y - rect.center.dy).abs() > rect.height / 2 - corner) {
              continue;
            }
            if (others.any((other) => other.contains(point))) continue;
            if (at(lit, point) != at(bare, point)) {
              fail('the shadow lies on $rect itself, at $point');
            }
          }
        }
      }
      var checked = 0;
      for (final rect in rects) {
        // Clear of the edge's own antialiasing, on the sides in view.
        for (final (side, point) in [
          ('below', Offset(rect.center.dx, rect.bottom.ceil() + 1)),
          ('left', Offset(rect.left.floor() - 2, rect.center.dy)),
          ('right', Offset(rect.right.ceil() + 1, rect.center.dy)),
        ]) {
          if (!(Offset.zero & size).contains(point)) continue;
          // Under another surface there is no shadow to see.
          if (rects.any((other) => other != rect && other.contains(point))) {
            continue;
          }
          checked++;
          expect(
            at(lit, point),
            lessThan(at(bare, point) * 0.93),
            reason: '$side of $rect',
          );
        }
      }
      expect(checked, greaterThan(1));
    });
  }
}
