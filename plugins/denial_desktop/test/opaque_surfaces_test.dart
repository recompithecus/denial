// Under `surfaces: opaque` nothing shows through a floating surface, whatever
// the user's opacity is: drawn over white and over black, it is the same.
import 'dart:math';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/desk_scenes.dart';
import 'support/casting_surfaces.dart';
import 'support/surface_scenes.dart';

const _tokens = ShellDesignTokens(
  id: 'opaque',
  surfaces: ShellSurfaces.opaque,
  home: ShellHomeTokens(folder: ShellFolderTokens(fill: ShellFolderFill.panel)),
  // What finds the surfaces, castingRects, asks for a shadow.
  elevation: ShellElevationTokens(
    shadow: ShellByInput.both(
      ShellElevationShadow(offset: Offset(0, 9), blur: 30, alpha: 0.6),
    ),
  ),
);

Future<(ByteData, List<Rect>)> _over(
  WidgetTester tester,
  SurfaceScene scene,
  Size size,
  Color ground,
) async {
  deskGround = [ground, ground];
  await pumpSurface(tester, scene, size, _tokens, backdrop: ground);
  final rects = castingRects();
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
}

void main() {
  const white = Color(0xffffffff);
  const black = Color(0xff000000);
  final onWhite = everyFloating(white);
  final onBlack = everyFloating(black);
  for (final (index, (scene, size)) in onWhite.indexed) {
    late ByteData light;
    testWidgets('${scene.name} over white', (tester) async {
      (light, _) = await _over(tester, scene, size, white);
    });
    testWidgets('${scene.name} is the same over black', (tester) async {
      final (dark, rects) = await _over(tester, onBlack[index].$1, size, black);
      expect(rects, isNotEmpty);
      for (final rect in rects) {
        final own = rect.deflate(1).intersect(Offset.zero & size);
        final corner = min(60, rect.shortestSide / 2);
        for (var y = own.top.ceil(); y < own.bottom.floor(); y++) {
          for (var x = own.left.ceil(); x < own.right.floor(); x++) {
            if ((x - rect.center.dx).abs() > rect.width / 2 - corner &&
                (y - rect.center.dy).abs() > rect.height / 2 - corner) {
              continue;
            }
            final at = (y * size.width.toInt() + x) * 4;
            if (listEquals(
              light.buffer.asUint8List(at, 3),
              dark.buffer.asUint8List(at, 3),
            )) {
              continue;
            }
            fail('the ground shows through $rect at $x, $y');
          }
        }
      }
    });
  }
}
