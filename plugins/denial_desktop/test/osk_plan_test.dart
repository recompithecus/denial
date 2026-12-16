import 'dart:ui';

import 'package:denial_desktop/src/widgets/osk/osk_cluster.dart';
import 'package:denial_desktop/src/widgets/osk/osk_plan.dart';
import 'package:denial_flutter_sdk/settings.dart' show ShellOskClusterPreset;
import 'package:test/test.dart';

const _rules = OskSplitRules();
const _handle = 24.0;
const _keysMax = 338.0;

OskSheetSize _sheet(
  Size view, {
  ShellOskClusterPreset preset = ShellOskClusterPreset.dpad,
  bool shortcuts = false,
}) => oskSheetSize(
  view,
  items: oskClusterItems(preset),
  anchors: oskClusterAnchors(preset),
  handle: _handle,
  keysMax: _keysMax,
  shortcuts: shortcuts,
);

/// The plan the sheet gets in [view].
OskPlan _sheetPlan(
  Size view, {
  ShellOskClusterPreset preset = ShellOskClusterPreset.dpad,
  bool shortcuts = false,
}) {
  final sheet = _sheet(view, preset: preset, shortcuts: shortcuts);
  return oskPlan(
    Size(view.width, sheet.height),
    items: oskClusterItems(preset),
    anchors: oskClusterAnchors(preset),
    shortcuts: shortcuts,
    family: sheet.family,
  );
}

OskPlan _plan(double width, double height, {OskFamily? family}) => oskPlan(
  Size(width, height),
  items: oskClusterItems(ShellOskClusterPreset.dpad),
  family: family,
);

const _views = [
  Size(405, 896),
  Size(896, 405),
  Size(896, 260),
  Size(1280, 300),
  Size(1904, 1061),
  Size(320, 700),
  Size(448, 260),
  Size(800, 1280),
];

void main() {
  group('split rule', () {
    test('one lp past the thumb reach splits', () {
      // Wide panels are not compact: 12 lp each side.
      final width = 2 * _rules.reach + 2 * 12;
      expect(_plan(width, 400).family, OskFamily.full);
      expect(_plan(width + 1, 400).family, OskFamily.split);
    });

    test('keys flatter than maxAspect split', () {
      // 700 lp wide and compact: full-width keys 63.9 lp wide; flatter
      // than 1.6 below 261.8 lp of panel.
      expect(_plan(700, 261).family, OskFamily.split);
      expect(_plan(700, 263).family, OskFamily.full);
    });

    test('a split that would fall under minPitch stays whole', () {
      // The halves keep minGap at 10.5 pitches: 371 lp inside 8 lp sides.
      expect(_plan(387, 150).family, OskFamily.split);
      expect(_plan(386, 150).family, OskFamily.full);
    });

    test('a cluster starts at three columns and only grows wider', () {
      int? last;
      for (var width = 600.0; width <= 1400; width++) {
        final columns = _plan(width, 262).cluster?.columns;
        if (last == null && columns != null) {
          expect(columns, _rules.clusterMinColumns, reason: '$width lp');
        }
        if (last != null) {
          expect(columns, isNotNull, reason: '$width lp');
          expect(columns, greaterThanOrEqualTo(last), reason: '$width lp');
        }
        last = columns ?? last;
      }
      expect(last, _rules.clusterMaxColumns);
    });
  });

  group('cluster', () {
    test('nothing in a preset is out of reach', () {
      for (final preset in ShellOskClusterPreset.values) {
        for (final view in _views) {
          for (final shortcuts in [false, true]) {
            final plan = _sheetPlan(view, preset: preset, shortcuts: shortcuts);
            if (!plan.split) continue;
            final where = '$preset $view';
            final cells = plan.cluster?.cells ?? const <OskClusterCell>[];
            final inCluster = {for (final cell in cells) cell.item};
            for (final item in oskClusterItems(preset)) {
              expect(
                inCluster.contains(item) || plan.rowItems.contains(item),
                isTrue,
                reason: '$where: $item',
              );
            }
            expect(
              inCluster.contains(OskClusterItem.presetSwitch) ||
                  plan.rowItems.contains(OskClusterItem.presetSwitch),
              isTrue,
              reason: '$where: the switch',
            );
            for (final item in inCluster) {
              final placed = cells.where((cell) => cell.item == item).length;
              expect(placed, item.keys.length, reason: '$where: $item whole');
              expect(plan.rowItems, isNot(contains(item)), reason: where);
            }
          }
        }
      }
    });

    test('the switch keeps the top-left cell in every preset', () {
      for (final preset in ShellOskClusterPreset.values) {
        final cluster = _sheetPlan(
          const Size(896, 405),
          preset: preset,
        ).cluster;
        final first = cluster!.cells.first;
        expect(first.item, OskClusterItem.presetSwitch);
        expect((first.column, first.row), (0, 0));
      }
    });

    test('the number pad keeps right of the arrows', () {
      final cluster = oskArrangeCluster(
        5,
        4,
        oskClusterItems(ShellOskClusterPreset.numpad),
        anchors: oskClusterAnchors(ShellOskClusterPreset.numpad),
      );
      int column(OskClusterItem item) => cluster.cells
          .where((cell) => cell.item == item)
          .map((cell) => cell.column)
          .reduce((a, b) => a < b ? a : b);
      expect(column(OskClusterItem.numpad), 2);
      expect(cluster.overflow, isNot(contains(OskClusterItem.numpad)));
    });
  });

  group('sheet height', () {
    test("Simon's phone keeps Denial's portrait sheet", () {
      final portrait = _sheet(const Size(405, 896));
      expect(portrait.family, OskFamily.full);
      expect(portrait.height, closeTo(896 * 0.3 + 52, 0.01));
      final withRow = _sheet(const Size(405, 896), shortcuts: true);
      expect(withRow.height, closeTo(896 * 0.3 + 52 + 52, 0.01));
    });

    test("Simon's landscape splits, with the whole D-pad, above the floor", () {
      final plan = _sheetPlan(const Size(896, 405));
      expect(plan.split, isTrue);
      expect(plan.cluster, isNotNull);
      expect(plan.cluster!.overflow, isEmpty);
      expect(plan.belowFloor, isFalse);
      expect(plan.drawn, greaterThanOrEqualTo(_rules.floor - 0.01));
    });

    test('the sizes match the approved mock-up', () {
      final landscape = _sheetPlan(const Size(896, 405));
      expect(_sheet(const Size(896, 405)).height, 262);
      expect(landscape.pitch, closeTo(64, 0.01));
      expect((landscape.cluster!.columns, landscape.cluster!.rows), (4, 4));
      final desktop = _sheetPlan(const Size(1904, 1061));
      expect(_sheet(const Size(1904, 1061)).height, closeTo(390, 0.01));
      expect(desktop.cluster!.columns, 5);
    });

    test('the floor holds wherever the view has room for it', () {
      for (var height = 200.0; height <= 1100; height += 10) {
        for (final width in <double>[320, 405, 448, 896, 1280, 1904]) {
          final view = Size(width, height);
          final sheet = _sheet(view);
          final plan = _sheetPlan(view);
          final most = height - oskAppMinimum - _handle;
          if (plan.belowFloor) {
            expect(sheet.height, closeTo(most, 1), reason: '$view');
          } else {
            expect(plan.drawn, greaterThanOrEqualTo(_rules.floor - 0.01));
          }
          expect(
            height - sheet.height - _handle,
            greaterThanOrEqualTo(oskAppMinimum - 0.01),
            reason: '$view: the app keeps a line',
          );
        }
      }
    });

    test('one lp under the least height is under the floor', () {
      double? least;
      for (var height = 100.0; height < 400; height++) {
        if (!_plan(896, height, family: OskFamily.split).belowFloor) {
          least = height;
          break;
        }
      }
      expect(least, isNotNull);
      expect(
        _plan(896, least! - 1, family: OskFamily.split).belowFloor,
        isTrue,
      );
      expect(_plan(896, least, family: OskFamily.split).belowFloor, isFalse);
      expect(_plan(896, least, family: OskFamily.split).drawn, closeTo(36, 1));
    });

    test('the bottom padding gives way before the keys go under the floor', () {
      final plan = _plan(896, 220, family: OskFamily.split);
      expect(plan.reflow, OskReflow.tightBottom);
      expect(plan.padding.bottom, 12);
    });
  });
}
