// The curves Motion names by role: Denial's own as each use was tuned, a
// theme's when it gives one, at once and in an animation already running.
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _own = <(Curve, Curve)>[
  (Motion.standard, Curves.easeOutCubic),
  (Motion.leave, Curves.easeInCubic),
  (Motion.travel, Curves.easeInOutCubic),
  (Motion.bannerEnter, Curves.fastOutSlowIn),
  (Motion.bannerLeave, Curves.fastOutSlowIn),
  (Motion.md3Emphasized, Cubic(0.2, 0, 0, 1)),
  (Motion.md3EmphasizedDecelerate, Cubic(0.05, 0.7, 0.1, 1)),
  (Motion.md3EmphasizedAccelerate, Cubic(0.3, 0, 0.8, 0.15)),
];

void main() {
  tearDown(() => Motion.useCurves(ShellCurveScale.denial));

  test('without a theme\'s, each is exactly the curve it was', () {
    for (final (role, own) in _own) {
      for (var i = 0; i <= 200; i++) {
        expect(role.transform(i / 200), own.transform(i / 200));
      }
    }
  });

  test('a theme\'s curve takes its role, and no other', () {
    const linear = Cubic(0.25, 0.25, 0.75, 0.75);
    Motion.useCurves(const ShellCurveScale(accelerate: linear));
    expect(Motion.md3EmphasizedAccelerate.transform(0.4), closeTo(0.4, 1e-3));
    expect(Motion.leave.transform(0.4), closeTo(0.4, 1e-3));
    expect(Motion.standard.transform(0.4), Curves.easeOutCubic.transform(0.4));
    expect(
      Motion.md3EmphasizedDecelerate.transform(0.4),
      const Cubic(0.05, 0.7, 0.1, 1).transform(0.4),
    );
  });

  testWidgets('a mounted theme sets them, for what already runs too', (
    tester,
  ) async {
    late AnimationController controller;
    addTearDown(() => controller.dispose());
    controller = AnimationController(vsync: tester)..value = 0.5;
    // Made once, as widgets make theirs.
    final running = CurvedAnimation(parent: controller, curve: Motion.standard);
    Widget themed(ShellCurveScale curves) => AnimatedShellTheme(
      duration: Duration.zero,
      data: ShellThemeData(
        tokens: ShellDesignTokens(
          id: 'curves',
          motion: ShellMotionScale(curves: curves),
        ),
      ),
      child: const SizedBox(),
    );
    await tester.pumpWidget(themed(ShellCurveScale.denial));
    expect(running.value, Curves.easeOutCubic.transform(0.5));
    await tester.pumpWidget(
      themed(const ShellCurveScale(standard: Cubic(0.9, 0, 1, 0.1))),
    );
    expect(running.value, lessThan(0.1));
    await tester.pumpWidget(themed(ShellCurveScale.denial));
    expect(running.value, Curves.easeOutCubic.transform(0.5));
  });
}
