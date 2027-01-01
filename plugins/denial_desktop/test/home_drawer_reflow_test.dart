import 'package:denial_desktop/src/launcher/home_drawer_reflow.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';
import 'package:test/test.dart';

/// Two columns of 100 x 50 tiles, 10 apart, in a 230 x 400 list.
DrawerGridMetrics _grid({required bool fromBottom}) => DrawerGridMetrics(
  viewport: const Size(230, 400),
  padding: const EdgeInsets.fromLTRB(10, 40, 10, 80),
  columns: 2,
  tileHeight: 50,
  columnGap: 10,
  rowGap: 10,
  fromBottom: fromBottom,
);

void main() {
  final down = _grid(fromBottom: false);
  final up = _grid(fromBottom: true);

  test('a grid runs down from the top, or up from the bottom', () {
    expect(down.tileAt(0), const Rect.fromLTWH(10, 40, 100, 50));
    expect(down.tileAt(3), const Rect.fromLTWH(120, 100, 100, 50));
    // 80 above the bottom edge, and the next row above it.
    expect(up.tileAt(0), const Rect.fromLTWH(10, 270, 100, 50));
    expect(up.tileAt(3), const Rect.fromLTWH(120, 210, 100, 50));
  });

  test('scrolling moves the tiles towards the end the list starts at', () {
    expect(down.tileAt(0, scroll: 30).top, 10);
    expect(up.tileAt(0, scroll: 30).top, 300);
  });

  test('beyond the far end no tile shows', () {
    expect(down.isBeyond(down.tileAt(12)), isTrue);
    expect(up.isBeyond(up.tileAt(12)), isTrue);
    expect(down.isBeyond(down.tileAt(4)), isFalse);
    expect(up.isBeyond(up.tileAt(4)), isFalse);
  });

  test('from the whole list to a search a tile slides to its new place, and '
      'the others shrink where they were', () {
    final reflow = DrawerReflow<String>(
      progress: const AlwaysStoppedAnimation(0),
      idOf: (item) => item,
    );
    reflow.start(
      from: ['a', 'b', 'c'],
      to: ['c', 'z'],
      was: down,
      metrics: up,
      scroll: 0,
    );
    // From the second row at the top to the first at the bottom.
    expect(reflow.offsetOf('c'), const Offset(0, 100 - 270));
    expect(reflow.scaleOf('z'), 0);
    expect([for (final tile in reflow.leaving) tile.item], ['a', 'b']);
    expect(reflow.leaving.first.rect, down.tileAt(0));
  });
}
