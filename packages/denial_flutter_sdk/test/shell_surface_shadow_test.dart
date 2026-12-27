// A theme's shadow in the pixels drawn: it falls off from the surface's own
// edge on every side, with no bare band where the offset moved it, and a
// see-through surface does not show it through itself.
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _panel = Rect.fromLTWH(140, 100, 160, 100);
const _corner = Radius.circular(20);
const _theme = ShellThemeData(
  tokens: ShellDesignTokens(
    id: 'shadow',
    elevation: ShellElevationTokens(
      shadow: ShellByInput(
        touch: ShellElevationShadow(
          offset: Offset(0, 10),
          blur: 34,
          alpha: 0.42,
        ),
        pointer: ShellElevationShadow(
          offset: Offset(0, 8),
          blur: 26,
          alpha: 0.45,
        ),
      ),
    ),
  ),
);

/// Each way a surface gets its shadow, round [fill].
final _ways = <String, Widget Function(BuildContext context, Color fill)>{
  'ShellFloating': (context, fill) => Positioned.fromRect(
    rect: _panel,
    child: ShellFloating(
      borderRadius: const BorderRadius.all(_corner),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: const BorderRadius.all(_corner),
        ),
      ),
    ),
  ),
  'RetainedWindowMotion': (context, fill) => Positioned.fill(
    child: RetainedWindowMotion(
      progress: kAlwaysCompleteAnimation,
      begin: _panel,
      end: _panel,
      beginRadius: _corner.x,
      endRadius: _corner.x,
      shadows: context.floatingShadow(),
      transformChild: false,
      child: ColoredBox(color: fill),
    ),
  ),
};

Future<int Function(double x, double y)> _draw(
  WidgetTester tester,
  ShellDensity density,
  WidgetBuilder surface, {
  ShellThemeData theme = _theme,
}) async {
  // Tests draw shadows without their blur unless told otherwise.
  debugDisableShadows = false;
  tester.view.physicalSize = const Size(440, 320);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: ShellTheme(
        data: theme,
        child: ShellDensityScope(
          density: density,
          child: RepaintBoundary(
            child: ColoredBox(
              color: const Color(0xffffffff),
              child: Builder(
                builder: (context) => Stack(children: [surface(context)]),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  final board = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  final bytes = (await tester.runAsync(() async {
    final image = await board.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!;
  }))!;
  await tester.pumpWidget(const SizedBox());
  debugDisableShadows = true;
  return (x, y) => bytes.getUint8((y.floor() * 440 + x.floor()) * 4);
}

/// The greys met walking out of the panel's edge, nearest first.
Map<String, List<int>> _outward(int Function(double, double) at) => {
  'below': [for (var i = 0.0; i < 60; i++) at(220, _panel.bottom + i)],
  'above': [for (var i = 1.0; i < 30; i++) at(220, _panel.top - i)],
  'left': [for (var i = 1.0; i < 50; i++) at(_panel.left - i, 160)],
  'right': [for (var i = 0.0; i < 50; i++) at(_panel.right + i, 160)],
};

void main() {
  for (final MapEntry(key: way, value: build) in _ways.entries) {
    for (final density in ShellDensity.values) {
      testWidgets('$way, ${density.name}: no gap at the edge', (tester) async {
        for (final fill in const [Color(0xff202020), Color(0x40202020)]) {
          final at = await _draw(tester, density, (context) {
            return build(context, fill);
          });
          _outward(at).forEach((side, greys) {
            expect(greys.first, lessThan(245), reason: '$side: $greys');
            for (var i = 1; i < greys.length; i++) {
              expect(
                greys[i],
                greaterThanOrEqualTo(greys[i - 1] - 1),
                reason: '$side, $i out: $greys',
              );
            }
          });
          // Inside, exactly what it is without a shadow.
          final bare = await _draw(
            tester,
            density,
            (context) => build(context, fill),
            theme: const ShellThemeData(),
          );
          for (final (x, y) in const [
            (141.0, 150.0),
            (220.0, 101.0),
            (220.0, 150.0),
            (220.0, 198.0),
          ]) {
            expect(at(x, y), bare(x, y), reason: '$fill at $x, $y');
          }
        }
      });
    }
  }

  testWidgets('the shadow follows the fade of its surface', (tester) async {
    Future<int> below(double opacity) async {
      final at = await _draw(
        tester,
        ShellDensity.touch,
        (context) => Positioned.fromRect(
          rect: _panel,
          child: ShellFloating(
            borderRadius: const BorderRadius.all(_corner),
            opacity: AlwaysStoppedAnimation(opacity),
            child: const SizedBox.expand(),
          ),
        ),
      );
      return at(220, _panel.bottom + 1);
    }

    final whole = 255 - await below(1);
    expect(whole, greaterThan(40));
    expect(255 - await below(0.5), closeTo(whole / 2, 2));
    expect(await below(0), 255);
  });
}
