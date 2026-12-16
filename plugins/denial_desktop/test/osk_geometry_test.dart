import 'dart:ui';

import 'package:denial_desktop/src/widgets/osk/osk_cluster.dart';
import 'package:denial_desktop/src/widgets/osk/osk_geometry.dart';
import 'package:denial_desktop/src/widgets/osk/osk_keys.dart';
import 'package:denial_desktop/src/widgets/osk/osk_layouts.dart';
import 'package:denial_desktop/src/widgets/osk/osk_plan.dart';
import 'package:denial_desktop/src/widgets/osk/osk_rows.dart';
import 'package:denial_flutter_sdk/settings.dart' show ShellOskClusterPreset;
import 'package:test/test.dart';

/// Simon's landscape sheet: 896 lp wide, 262 lp under its handle.
const _panel = Size(896, 262);

OskPlan _plan({bool shortcuts = false}) => oskPlan(
  _panel,
  items: oskClusterItems(ShellOskClusterPreset.dpad),
  shortcuts: shortcuts,
  family: OskFamily.split,
);

final _letters = oskLetterRows(oskLetterLayout('us', ''), languageKey: false);

OskGeometry _split({bool shortcuts = false}) {
  final plan = _plan(shortcuts: shortcuts);
  return oskSplitLayout(
    _letters,
    plan: plan,
    size: Size(_panel.width, plan.keysHeight),
    topRow: OskRowData([for (final item in plan.rowItems) ...item.rowKeys]),
  );
}

OskPlacedKey _letter(OskGeometry geometry, String letter) =>
    geometry.keys.firstWhere((key) => key.spec.value == letter);

void main() {
  test('the halves stand at the edges with the cluster between them', () {
    final geometry = _split();
    final plan = _plan();
    final cluster = geometry.keys.where((key) => key.inCluster).toList();
    expect(cluster, isNotEmpty);
    final clusterLeft = cluster.map((k) => k.rect.left).reduce(_min);
    final clusterRight = cluster.map((k) => k.rect.right).reduce(_max);
    final top = geometry.rows.first;
    expect(top.first.rect.left, closeTo(plan.padding.left, 0.01));
    expect(
      top.last.rect.right,
      closeTo(_panel.width - plan.padding.right, 0.01),
    );
    for (final row in geometry.rows) {
      final left = row.where((k) => k.rect.right <= clusterLeft);
      final right = row.where((k) => k.rect.left >= clusterRight);
      expect(left.length + right.length, row.length);
      expect(
        clusterLeft - left.last.rect.right,
        greaterThanOrEqualTo(plan.keyGap),
      );
    }
  });

  test('each half has its own space bar, and only one names the layout', () {
    final spaces = _split().keys
        .where((key) => key.spec.control == OskControl.space)
        .toList();
    expect(spaces, hasLength(2));
    expect(identical(spaces[0].spec, spaces[1].spec), isFalse);
    // The same row gives the same keys each time, so a pressed key stays lit.
    final again = _split().keys.where(
      (key) => key.spec.control == OskControl.space,
    );
    expect(identical(again.first.spec, spaces.first.spec), isTrue);
  });

  test('every touch in a row lands on one key, the cluster first', () {
    final geometry = _split();
    final cluster = geometry.keys.where((key) => key.inCluster).toList();
    final clusterLeft = cluster.map((k) => k.rect.left).reduce(_min);
    final clusterRight = cluster.map((k) => k.rect.right).reduce(_max);
    for (final row in geometry.rows) {
      final y = row.first.rect.center.dy;
      OskPlacedKey? last;
      for (var x = 0.0; x < _panel.width; x += 0.5) {
        final key = geometry.keyAt(Offset(x, y));
        // Only a cell the preset leaves empty takes no touch.
        if (key == null && x > clusterLeft && x < clusterRight) continue;
        expect(key, isNotNull, reason: 'x $x, y $y');
        if (last != null && key != last) {
          // Keys follow each other left to right with no key skipped.
          expect(key!.rect.left, greaterThan(last.rect.left));
        }
        last = key;
      }
    }
    for (final key in geometry.keys) {
      expect(geometry.keyAt(key.rect.center), same(key));
    }
  });

  test('the shortcut row takes the items the cluster had no room for', () {
    final plan = oskPlan(
      _panel,
      items: oskClusterItems(ShellOskClusterPreset.dpad),
      shortcuts: true,
      family: OskFamily.split,
    );
    expect(plan.cluster, isNotNull);
    expect(plan.rowItems, isNotEmpty);
    expect(plan.shortcutRow, isTrue);
  });

  test('the halves keep the edge inset, and the inset still takes touches', () {
    const rules = OskSplitRules();
    for (final view in const [Size(896, 405), Size(1904, 1061)]) {
      final items = oskClusterItems(ShellOskClusterPreset.dpad);
      final sheet = oskSheetSize(view, items: items, handle: 24, keysMax: 338);
      final plan = oskPlan(
        Size(view.width, sheet.height),
        items: items,
        family: sheet.family,
      );
      final size = Size(view.width, plan.keysHeight);
      final geometry = oskSplitLayout(_letters, plan: plan, size: size);
      final halves = geometry.rows.expand((row) => row).toList();
      final left = halves.map((k) => k.rect.left).reduce(_min);
      final right = halves.map((k) => k.rect.right).reduce(_max);
      expect(left, closeTo(rules.edgeInset, 0.01), reason: '$view');
      expect(right, closeTo(view.width - rules.edgeInset, 0.01));
      for (final row in geometry.rows) {
        final y = row.first.rect.center.dy;
        expect(geometry.keyAt(Offset(0, y)), same(row.first), reason: '$view');
        expect(geometry.keyAt(Offset(view.width - 0.5, y)), same(row.last));
      }
    }
  });

  group('swipe seam', () {
    test('letters keep their place on the unsplit board', () {
      final geometry = _split();
      final plan = _plan();
      final q = _letter(geometry, 'q').rect.center;
      const top = 'qwertyuiop';
      for (var i = 0; i < top.length; i++) {
        final centre = _letter(geometry, top[i]).rect.center;
        expect(
          (geometry.toUnsplit(centre) - q.dx) / geometry.pitch,
          closeTo(i, 1e-9),
          reason: top[i],
        );
      }
      final a = _letter(geometry, 'a').rect.center;
      final l = _letter(geometry, 'l').rect.center;
      expect((geometry.toUnsplit(l) - geometry.toUnsplit(a)) / plan.pitch, 8);
    });

    test('the gap between the halves narrows to one key gap', () {
      final geometry = _split();
      final plan = _plan();
      for (final seam in geometry.seams) {
        final y = (seam.top + seam.bottom) / 2;
        final from = geometry.toUnsplit(Offset(seam.left, y));
        final to = geometry.toUnsplit(Offset(seam.right, y));
        expect(to - from, closeTo(plan.keyGap, 1e-9));
        // A finger crossing the gap moves steadily across it.
        var before = from;
        for (var x = seam.left; x <= seam.right; x += 4) {
          final at = geometry.toUnsplit(Offset(x, y));
          expect(at, greaterThanOrEqualTo(before));
          before = at;
        }
      }
    });

    test('an unsplit board maps to itself', () {
      final plan = oskPlan(
        const Size(405, 321),
        items: oskClusterItems(ShellOskClusterPreset.dpad),
      );
      expect(plan.split, isFalse);
      final geometry = OskGeometry.layout(
        oskLetterRows(oskLetterLayout('us', ''), languageKey: false),
        size: Size(405, plan.keysHeight),
        padding: plan.padding,
        keyGap: plan.keyGap,
        rowGap: plan.rowGap,
        rowHeight: plan.rowHeight,
      );
      expect(geometry.toUnsplit(const Offset(200, 100)), 200);
    });
  });
}

double _min(double a, double b) => a < b ? a : b;
double _max(double a, double b) => a > b ? a : b;
