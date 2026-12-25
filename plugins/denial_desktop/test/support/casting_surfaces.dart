// Every floating surface the scenes draw, and where each is on the screen.
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desk_scenes.dart';
import 'floating_scenes.dart';
import 'pin_reach.dart';
import 'surface_scenes.dart';

const _phone = Size(608, 1344);

/// Every floating surface there is a scene for; [ground] is what the lock
/// lies on.
List<(SurfaceScene, Size)> everyFloating(Color ground) => [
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
      (scene, _phone),
  (pinScene(password: true, wallpaper: ground), _phone),
];

/// The surfaces on screen that cast a theme's shadow, as they are drawn.
List<Rect> castingRects() {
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
      case Material(:final shape?) when '${shape.runtimeType}' == '_MenuShape':
        found.add(rectOf(element));
      case final panel when '${panel.runtimeType}' == '_GrowingPanel':
        found.add(rectOf(element));
    }
  }
  return found;
}
