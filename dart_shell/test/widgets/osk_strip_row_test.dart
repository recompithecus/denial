import 'package:denial_desktop/src/widgets/osk/osk_strip_row.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the row plan', () {
    test('at asama the keys stand over the letters, nine in view', () {
      // 540 lp less the 56 lp toggle; the first key at the letters' 8 lp
      // edge; letters 52.9 lp apart, 5 lp gaps.
      final plan = OskStripRowPlan.of(
        width: 484,
        letterPitch: 52.9,
        gap: 5,
        start: 8,
      );
      const room = 484 - 8 + 5;
      // From the strip's edge there is room for more than 8.4 keys at a
      // letter's pitch, so each key stands over a letter.
      expect(room / 8.4, greaterThan(52.9));
      expect(plan.pitch, 52.9);
      expect(plan.keys, OskStripRowPlan.order);
      expect(plan.capLeft(0), 8);
      expect(room / plan.pitch, greaterThan(9));
      expect(plan.contentWidth, greaterThan(484));
    });

    test('with room to spare a key has a letter key\'s pitch', () {
      final plan = OskStripRowPlan.of(
        width: 900,
        letterPitch: 59,
        gap: 6,
        start: 12,
      );
      expect(plan.pitch, 59);
      expect(plan.capWidth, 53);
      expect(plan.contentWidth, 12 + 17 * 59);
      expect(plan.capLeft(0), 12);
      expect(plan.capLeft(1), 71);
    });

    test('a leading slot moves the first key and narrows the room', () {
      final bare = OskStripRowPlan.of(
        width: 484,
        letterPitch: 59,
        gap: 5,
        start: 8,
      );
      final mic = OskStripRowPlan.of(
        width: 484,
        letterPitch: 59,
        gap: 5,
        start: 56 + 5,
      );
      expect(mic.capLeft(0), 61);
      expect(mic.pitch, lessThan(bare.pitch));
    });

    test('the pitch never goes under 34 lp; then the arrows lead', () {
      final narrow = OskStripRowPlan.of(
        width: 248,
        letterPitch: 33,
        gap: 5,
        start: 5,
      );
      expect(narrow.pitch, OskStripRowPlan.minPitch);
      expect(narrow.keys.take(4), [
        OskStripKey.left,
        OskStripKey.up,
        OskStripKey.down,
        OskStripKey.right,
      ]);
      expect(narrow.keys.toSet(), OskStripKey.values.toSet());
    });

    test('one lp either side of eight keys of room at the minimum', () {
      final eight = OskStripRowPlan.minPitch * 8;
      OskStripRowPlan plan(double width) =>
          OskStripRowPlan.of(width: width, letterPitch: 59, gap: 5, start: 5);
      expect(plan(eight).keys, OskStripRowPlan.order);
      expect(plan(eight - 1).keys, OskStripRowPlan.narrowOrder);
    });

    test('no room gives the minimum pitch, not a crash', () {
      final none = OskStripRowPlan.of(
        width: -3,
        letterPitch: 59,
        gap: 5,
        start: 8,
      );
      expect(none.pitch, OskStripRowPlan.minPitch);
    });
  });

  group('the row\'s fades', () {
    test('at rest only the right edge fades', () {
      final f = OskStripRowPlan.fadeAt(width: 400, offset: 0, maxOffset: 500);
      expect(f.hiddenTo, 0);
      expect(f.shownFrom, 0);
      expect(f.shownTo, closeTo(380 / 400, 1e-9));
    });

    test('scrolled, the left edge fades as the right one does', () {
      final f = OskStripRowPlan.fadeAt(width: 400, offset: 40, maxOffset: 500);
      expect(f.hiddenTo, 0);
      expect(f.shownFrom, closeTo(20 / 400, 1e-9));
      expect(f.shownTo, closeTo(380 / 400, 1e-9));
    });

    test('scrolled to the end, only the left edge fades', () {
      final f = OskStripRowPlan.fadeAt(width: 400, offset: 500, maxOffset: 500);
      expect(f.shownFrom, closeTo(20 / 400, 1e-9));
      expect(f.shownTo, 1);
    });

    test('keys scrolled under a leading slot fade out at its edge', () {
      final rest = OskStripRowPlan.fadeAt(
        width: 400,
        offset: 0,
        maxOffset: 500,
        leading: 56,
      );
      expect(rest.hiddenTo, 0);
      expect(rest.shownFrom, 0);
      final f = OskStripRowPlan.fadeAt(
        width: 400,
        offset: 40,
        maxOffset: 500,
        leading: 56,
      );
      expect(f.hiddenTo, closeTo(56 / 400, 1e-9));
      expect(f.shownFrom, closeTo(76 / 400, 1e-9));
    });
  });
}
