// The strip's layout as a function of its length: what yields and in which
// order, one lp either side of every threshold, and that nothing overlaps,
// leaves the bar or goes missing at any length.
import 'package:denial_top_bar/src/strip/strip_plan.dart';
import 'package:flutter_test/flutter_test.dart';

StripContent _content({
  int tray = 3,
  int workspaces = 4,
  int marks = 2,
  bool media = true,
  double? battery = 65,
  List<StripLength> load = const [StripLength(68, 77), StripLength(76, 85)],
}) => StripContent(
  padding: 6,
  square: 30,
  clock: 48,
  clockWithDate: 128,
  tray: tray,
  workspaces: workspaces,
  workspacesTogether: 53,
  media: media,
  mediaTitle: media ? 110 : null,
  marks: marks,
  battery: battery,
  load: load,
);

/// The shortest bar whose parts all fit at [step].
double _least(StripStep step, StripContent content) {
  for (var length = 0.0; ; length++) {
    if (planStrip(length, content).step.index <= step.index &&
        planStrip(length, content).fits) {
      return length;
    }
  }
}

void main() {
  test('the parts yield in the order of the design', () {
    final content = _content();
    final seen = <StripStep>[];
    for (var length = 1600.0; length > 100; length--) {
      final step = planStrip(length, content).step;
      if (seen.isEmpty || seen.last != step) seen.add(step);
    }
    expect(seen, StripStep.values);
  });

  test('one lp short of a step takes the next one', () {
    final content = _content();
    for (final step in StripStep.values.take(StripStep.values.length - 1)) {
      final least = _least(step, content);
      expect(planStrip(least, content).step, step);
      expect(
        planStrip(least - 1, content).step,
        StripStep.values[step.index + 1],
      );
    }
  });

  test('the widths of the design, with the design\'s content', () {
    StripStep at(double length) => planStrip(length, _content()).step;
    expect(at(1280), StripStep.everything);
    expect(at(1024), StripStep.everything);
    expect(at(800), StripStep.everything);
    expect(at(640), StripStep.mediaGlyph);
    expect(at(480), StripStep.loadInMore);
    expect(at(360), StripStep.trayAndMarksInMore);
  });

  test('nothing overlaps, leaves the bar or goes missing at any length', () {
    for (final tray in [0, 1, 14]) {
      for (final workspaces in [0, 1, 4, 9]) {
        for (final marks in [0, 2]) {
          for (final media in [false, true]) {
            for (final battery in [null, 65.0]) {
              for (final load in [
                const <StripLength>[],
                const [StripLength(68, 77), StripLength(68), StripLength(110)],
              ]) {
                final content = _content(
                  tray: tray,
                  workspaces: workspaces,
                  marks: marks,
                  media: media,
                  battery: battery,
                  load: load,
                );
                for (var length = 60.0; length <= 1600; length += 7) {
                  final plan = planStrip(length, content);
                  _holds(plan, length, content);
                }
              }
            }
          }
        }
      }
    }
  });

  test('the clock and the battery stay on the bar', () {
    for (var length = 60.0; length < 1600; length++) {
      final plan = planStrip(length, _content());
      expect(plan.slot(StripPart.clock), isNotNull);
      expect(plan.slot(StripPart.battery), isNotNull);
    }
  });

  test('the clock ends the bar and the tray starts it', () {
    final plan = planStrip(1280, _content());
    expect(plan.slots.first.part, StripPart.tray);
    expect(plan.slots.first.start, 6);
    expect(plan.slots.last.part, StripPart.clock);
    expect(plan.slots.last.end, 1280 - 6);
    // The workspaces follow the tray.
    expect(plan.slot(StripPart.workspace, 1)!.start, 6 + 3 * 30);
  });

  test('a load at 100 % grows in place, the step stays', () {
    final full = _content(
      load: const [StripLength(77, 77), StripLength(85, 85)],
    );
    for (var length = 60.0; length < 1600; length++) {
      expect(
        planStrip(length, full).step,
        planStrip(length, _content()).step,
        reason: '$length',
      );
    }
  });

  test('one workspace never folds into a longer item', () {
    final plan = planStrip(200, _content(workspaces: 1));
    expect(plan.slot(StripPart.workspaces), isNull);
    expect(plan.slot(StripPart.workspace, 1), isNotNull);
  });

  test('a bar shorter than its last step scrolls', () {
    final plan = planStrip(120, _content());
    expect(plan.fits, isFalse);
    expect(plan.length, greaterThan(120));
  });
}

void _holds(StripPlan plan, double length, StripContent content) {
  String why() => '$length: ${plan.step.name} ${plan.slots}';
  var end = content.padding;
  for (final slot in plan.slots) {
    if (slot.start < end - 0.001) fail('overlap at ${why()}');
    end = slot.end;
  }
  if (end > plan.length - content.padding + 0.001) fail('overflow at ${why()}');
  if (plan.fits && plan.length != length) fail('length at ${why()}');

  // Every part is on the bar or in More, once.
  int count(StripPart part) => plan.slots.where((s) => s.part == part).length;
  final more = count(StripPart.more) == 1;
  void on(StripPart part, int wanted, bool inMore) {
    final shown = count(part);
    if (shown == wanted) return;
    if (shown == 0 && inMore && more) return;
    fail('$part $shown of $wanted at ${why()}');
  }

  on(StripPart.tray, content.tray, plan.trayAndMarksInMore);
  on(StripPart.mark, content.marks, plan.trayAndMarksInMore);
  on(StripPart.load, content.load.length, plan.loadInMore);
  on(StripPart.media, content.media ? 1 : 0, plan.mediaInMore);
  on(StripPart.battery, content.battery == null ? 0 : 1, false);
  on(StripPart.clock, 1, false);
  if (count(StripPart.workspaces) == 0) {
    on(StripPart.workspace, content.workspaces, false);
  }
}
