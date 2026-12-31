import 'package:denial_desktop/src/widgets/shade/extra_dim_range.dart';
import 'package:denial_desktop/src/widgets/shade/liquid_bar_detent.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:test/test.dart';

void main() {
  test('the bar is the backlight above the stop and dimming below it', () {
    const stop = ExtraDimRange.boundary;
    expect(
      ExtraDimRange.levels(1),
      const ExtraDimLevels(backlight: 1, dimming: 1),
    );
    expect(
      ExtraDimRange.levels(stop),
      const ExtraDimLevels(backlight: 0.01, dimming: 1),
    );
    expect(
      ExtraDimRange.levels(0),
      const ExtraDimLevels(backlight: 0.01, dimming: 0.25),
    );
    // Halfway into extra dim: half the way to Settings' floor.
    expect(ExtraDimRange.levels(stop / 2).dimming, closeTo(0.625, 1e-9));
    expect(ExtraDimRange.readout(stop / 2), '50');
    expect(ExtraDimRange.readout(1), '100');
    expect(ExtraDimRange.readout(stop), '1');

    for (final value in [0.0, 0.1, stop, 0.55, 1.0]) {
      final levels = ExtraDimRange.levels(value);
      expect(
        ExtraDimRange.value(
          backlight: levels.backlight,
          dimming: levels.dimming,
        ),
        closeTo(value, 1e-9),
      );
    }
    // Dimming lifted to none by deniald, with the backlight at its floor:
    // the bar rests on the stop.
    expect(ExtraDimRange.value(backlight: 0.01, dimming: 1), stop);
    // Any dimming is extra dim, whatever the backlight.
    expect(ExtraDimRange.value(backlight: 0.6, dimming: 0.25), 0);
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
