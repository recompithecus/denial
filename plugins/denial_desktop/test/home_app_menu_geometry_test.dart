import 'dart:ui';

import 'package:denial_desktop/src/launcher/home_app_menu_geometry.dart';
import 'package:test/test.dart';

/// A phone of 608 x 1344 lp with a 41 lp status bar, as Simon's.
const _phone = AppMenuBounds(screen: Size(608, 1344), top: 41, bottom: 12);

/// The lifted icon (85 lp at 1.12) and the face of a tile at [cell].
({Rect icon, Rect tile}) _tileAt(Offset cell) {
  final tile = Rect.fromLTWH(cell.dx, cell.dy, 124.5, 129);
  final icon = Rect.fromCenter(
    center: Offset(tile.center.dx, tile.top + 46),
    width: 95.2,
    height: 95.2,
  );
  return (icon: icon, tile: tile);
}

void main() {
  const menu = Size(360, 382);

  test('opens above the icon, centred on it, where it fits', () {
    final at = _tileAt(const Offset(241.5, 1008));
    final place = placeAppMenu(
      icon: at.icon,
      tile: at.tile,
      size: menu,
      bounds: _phone,
    );
    expect(place.side, AppMenuSide.above);
    expect(place.rect.bottom, closeTo(at.icon.top - 14, 1e-9));
    expect(place.rect.center.dx, closeTo(at.icon.center.dx, 1e-9));
  });

  test('opens below the label in the top row', () {
    final at = _tileAt(const Offset(22, 66));
    final place = placeAppMenu(
      icon: at.icon,
      tile: at.tile,
      size: menu,
      bounds: _phone,
    );
    expect(place.side, AppMenuSide.below);
    expect(place.rect.top, closeTo(at.tile.bottom + 14, 1e-9));
    expect(place.rect.left, 22, reason: 'kept off the left edge');
  });

  test('never leaves the screen nor covers the icon', () {
    final screen = Offset.zero & _phone.screen;
    for (final size in const [Size(300, 238), Size(360, 382), Size(420, 700)]) {
      for (var x = 22.0; x < 500; x += 146.5) {
        for (var y = 66.0; y < 1200; y += 181.6) {
          final at = _tileAt(Offset(x, y));
          final place = placeAppMenu(
            icon: at.icon,
            tile: at.tile,
            size: size,
            bounds: _phone,
          );
          final rect = place.rect;
          expect(screen.inflate(1e-6).contains(rect.topLeft), isTrue);
          expect(screen.inflate(1e-6).contains(rect.bottomRight), isTrue);
          expect(rect.overlaps(at.icon), isFalse, reason: '$x, $y, $size');
          expect(rect.top, greaterThanOrEqualTo(_phone.top - 1e-9));
        }
      }
    }
  });

  test('beside the icon in a short landscape screen, else scrolling', () {
    const landscape = AppMenuBounds(
      screen: Size(1344, 608),
      top: 41,
      bottom: 12,
    );
    final at = _tileAt(const Offset(242, 250));
    final beside = placeAppMenu(
      icon: at.icon,
      tile: at.tile,
      size: const Size(360, 450),
      bounds: landscape,
    );
    expect(beside.side, AppMenuSide.right);
    expect(beside.rect.left, closeTo(at.icon.right + 14, 1e-9));

    const narrow = AppMenuBounds(screen: Size(420, 608), top: 41, bottom: 12);
    final scrolling = placeAppMenu(
      icon: at.icon.translate(-140, 0),
      tile: at.tile.translate(-140, 0),
      size: const Size(360, 450),
      bounds: narrow,
    );
    expect(scrolling.rect.height, lessThan(450));
    expect(scrolling.rect.overlaps(at.icon.translate(-140, 0)), isFalse);
  });

  test(
    'the rubber band follows, then gives ever less, under half the slop',
    () {
      expect(rubberBand(0, 24), 0);
      expect(rubberBand(24, 24), 6);
      expect(rubberBand(-24, 24), -6);
      var last = 0.0;
      for (var pull = 1.0; pull < 400; pull += 7) {
        final travel = rubberBand(pull, 24);
        expect(travel, greaterThan(last));
        expect(travel, lessThan(12));
        last = travel;
      }
    },
  );

  test("a pointer's menu opens down-right and flips at the edges", () {
    const screen = Size(1280, 800);
    const size = Size(208, 210);
    expect(
      placePointerMenu(const Offset(330, 220), size, screen).topLeft,
      const Offset(330, 220),
    );
    expect(
      placePointerMenu(const Offset(1200, 700), size, screen).topLeft,
      const Offset(992, 490),
    );
  });
}
