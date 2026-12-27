// The open shade fills the screen at every size, also below its 1220/3
// reference, where it is drawn smaller than it is laid out. Beside a cutout
// its clock still ends before the buttons.
import 'package:denial_desktop/src/widgets/shade/quick_settings_panel.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_desktop/src/widgets/shade/shade_reference_geometry.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _sizes = <String, Size>{
  'phone 540': Size(540, 1195),
  'phone 412': Size(412, 915),
  'phone 360': Size(360, 800),
  'phone 320': Size(320, 640),
  'landscape 1195': Size(1195, 540),
  'landscape 640': Size(640, 360),
};

Rect _paintedRect(RenderBox box) =>
    MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  EdgeInsets padding = const EdgeInsets.only(top: 32),
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWith(
          (ref) => Stream.value(DateTime(2026, 9, 30, 22, 58)),
        ),
      ],
      child: ShellTheme(
        // Opaque: the test engine draws no backdrop blur.
        data: const ShellThemeData(transparencyMode: ShellTransparencyMode.off),
        child: DenialLocalizationScope(
          locale: const Locale('en'),
          twentyFourHourClock: false,
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              devicePixelRatio: 2,
              padding: padding,
              disableAnimations: true,
            ),
            child: Directionality(
              textDirection: direction,
              child: const ShellDefaultTextStyle(
                child: QuickSettingsShade(progress: AlwaysStoppedAnimation(1)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('$name: the header buttons sit at the end of the screen', (
      tester,
    ) async {
      await _pump(tester, size);
      final actions = _paintedRect(
        tester.renderObject<RenderBox>(find.byType(ShadeActions)),
      );
      expect(
        actions.right,
        closeTo(
          size.width -
              ShadeHeaderClock.inset * colorOsShadeScaleForViewport(size),
          0.5,
        ),
      );
      await _end(tester);
    });
  }

  for (final direction in TextDirection.values) {
    testWidgets('${direction.name}: the clock ends before the buttons beside a '
        'cutout on their side', (tester) async {
      await _pump(
        tester,
        const Size(540, 1195),
        padding: direction == TextDirection.ltr
            ? const EdgeInsets.only(top: 32, right: 48)
            : const EdgeInsets.only(top: 32, left: 48),
        direction: direction,
      );
      final actions = _paintedRect(
        tester.renderObject<RenderBox>(find.byType(ShadeActions)),
      );
      final texts = find.descendant(
        of: find.byKey(const ValueKey('shade-header')),
        matching: find.byType(RichText),
      );
      final clock = _paintedRect(
        tester.renderObject<RenderBox>(
          texts.at(
            texts.evaluate().toList().indexWhere(
              (element) => (element.widget as RichText).text
                  .toPlainText()
                  .contains('58'),
            ),
          ),
        ),
      );
      expect(clock.overlaps(actions), isFalse, reason: '$clock $actions');
      await _end(tester);
    });
  }
}

/// Ends the shade and lets its services' timers run out.
Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}
