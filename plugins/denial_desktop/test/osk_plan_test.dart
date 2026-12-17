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

  group('edge inset', () {
    // Simon's landscape sheet: compact, 64 lp keys, 5 lp key gaps.
    const height = 262.0;
    OskPlan split(double width) =>
        _plan(width, height, family: OskFamily.split);

    test("the halves keep the inset on Simon's phone and a desktop", () {
      for (final view in const [Size(896, 405), Size(1904, 1061)]) {
        final plan = _sheetPlan(view);
        expect(plan.split, isTrue, reason: '$view');
        expect(plan.padding.left, _rules.edgeInset, reason: '$view');
        expect(plan.padding.right, _rules.edgeInset, reason: '$view');
        // The right half's outer edge is the inset in from the panel's.
        final rightEdge = plan.padding.left + 10 * plan.pitch - plan.keyGap;
        expect(
          rightEdge + plan.shift,
          closeTo(view.width - _rules.edgeInset, 0.01),
          reason: '$view',
        );
      }
    });

    test('a whole keyboard keeps the side padding', () {
      final portrait = _sheetPlan(const Size(405, 896));
      expect(portrait.split, isFalse);
      expect((portrait.padding.left, portrait.padding.right), (8, 8));
      expect(_plan(744, 400).padding.left, 12);
    });

    test('the inset gives way one lp past where the halves keep minGap', () {
      // 10.5 keys of 64 lp, less two key gaps, plus minGap and two insets.
      expect(split(750).padding.left, 32);
      expect(split(750).pitch, closeTo(64, 0.01));
      expect(split(749).padding.left, closeTo(31.5, 0.01));
      expect(split(749).pitch, closeTo(64, 0.01));
    });

    test('the keys shrink only once the inset is down to the side', () {
      expect(split(702).padding.left, closeTo(8, 0.01));
      expect(split(702).pitch, closeTo(64, 0.01));
      expect(split(701).padding.left, closeTo(8, 0.01));
      expect(split(701).pitch, lessThan(64));
    });

    test('the cluster columns move 48 lp wider with the inset', () {
      // Room between the halves: width - 2 x 32 - 10.5 x 64 + 2 x 5,
      // less two 12 lp margins; a column takes 45 lp.
      expect(split(879).cluster, isNull);
      expect(split(880).cluster?.columns, 3);
      expect(split(924).cluster?.columns, 3);
      expect(split(925).cluster?.columns, 4);
    });

    test('the inset never takes a split away', () {
      // The narrowest split of the minPitch test keeps the side padding.
      final plan = _plan(387, 150);
      expect(plan.split, isTrue);
      expect(plan.padding.left, closeTo(8, 0.01));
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

    test("Simon's landscape splits, with a cluster, above the floor", () {
      final plan = _sheetPlan(const Size(896, 405));
      expect(plan.split, isTrue);
      expect(plan.cluster, isNotNull);
      // The edge inset takes the D-pad's fourth column: its last items go
      // to the shortcut row.
      expect(plan.cluster!.overflow, isNotEmpty);
      expect(plan.belowFloor, isFalse);
      expect(plan.drawn, greaterThanOrEqualTo(_rules.floor - 0.01));
    });

    test('the sizes match the approved mock-up', () {
      final landscape = _sheetPlan(const Size(896, 405));
      expect(_sheet(const Size(896, 405)).height, 262);
      expect(landscape.pitch, closeTo(64, 0.01));
      expect((landscape.cluster!.columns, landscape.cluster!.rows), (3, 4));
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
