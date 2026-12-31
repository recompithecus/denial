import 'package:denial_desktop/src/widgets/shade/brightness_range_bar.dart';
import 'package:denial_flutter_sdk/brightness.dart';
import 'package:denial_desktop/src/widgets/shade/liquid_bar_detent.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:test/test.dart';

void main() {
  BrightnessSliderState mapping(double position, [double? stop]) =>
      BrightnessSliderState(
        value: position,
        onChanged: (_) {},
        onChangeEnd: (_) {},
        boundary: stop == null
            ? null
            : BrightnessBoundary(at: stop, belowIcon: Icons.dark_mode_rounded),
      );

  test('absent or invalid mappings leave the standard bar in control', () {
    expect(validBrightnessMapping(null), isNull);
    for (final invalid in [double.nan, double.infinity, -0.1, 1.1]) {
      expect(validBrightnessMapping(mapping(invalid)), isNull);
      expect(validBrightnessMapping(mapping(0.5, invalid)), isNull);
    }
    for (final end in [0.0, 1.0]) {
      expect(validBrightnessMapping(mapping(0.5, end)), isNull);
      for (final state in [mapping(end), mapping(end, 0.4)]) {
        expect(validBrightnessMapping(state), same(state));
      }
    }
  });

  group('a drag down to the stop', () {
    const detent = LiquidBarDetent(at: 0.4, belowIcon: Icons.dark_mode_rounded);
    const height = 100.0;

    test('waits there for 24 px, then goes on from it', () {
      final drag = DetentDrag(detent, 0.5);
      expect(drag.move(10, height), DetentCrossing.none);
      expect(drag.value, closeTo(0.4, 1e-9));
      expect(drag.pull, 0);
      expect(drag.move(20, height), DetentCrossing.none);
      expect(drag.value, closeTo(0.4, 1e-9));
      expect(drag.pull, closeTo(20, 1e-9));
      expect(drag.tension, closeTo(20 / 24, 1e-9));
      // The level goes on by what the finger pulled beyond the stop, with
      // no jump.
      expect(drag.move(6, height), DetentCrossing.brokeThrough);
      expect(drag.value, closeTo(0.38, 1e-9));
      expect(drag.pull, 0);
      expect(drag.move(8, height), DetentCrossing.none);
      expect(drag.value, closeTo(0.30, 1e-9));
    });

    test('backing off the stop moves up from it', () {
      final drag = DetentDrag(detent, 0.5);
      drag.move(20, height);
      expect(drag.value, closeTo(0.4, 1e-9));
      drag.move(-15, height);
      expect(drag.value, closeTo(0.45, 1e-9));
    });

    test('going up passes it freely', () {
      final drag = DetentDrag(detent, 0.2);
      expect(drag.move(-30, height), DetentCrossing.crossedUp);
      expect(drag.value, closeTo(0.5, 1e-9));
      expect(drag.pull, 0);
    });

    test('stretches the bar along a rubber curve to its reach', () {
      expect(detent.stretch(0), 0);
      expect(detent.stretch(12), closeTo(7.5, 1e-9));
      expect(detent.stretch(24), closeTo(10, 1e-9));
      expect(detent.stretch(48), closeTo(10, 1e-9));
    });
  });
}
