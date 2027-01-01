import 'package:denial_desktop/src/state/app_deck.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

DeckGeometry _deck(Size size, {Rect? room}) => DeckGeometry(
  size: size,
  padding: EdgeInsets.zero,
  windowRadius: 0,
  switchRadius: 0,
  ltr: true,
  homeIconSize: 85,
  room: room,
);

void main() {
  group('a recents card in its room', () {
    test("with no room, Denial's centred card, as before", () {
      final card = _deck(const Size(1195, 540)).card;
      expect(card.height, closeTo(540 * 0.63, 0.01));
      expect(card.center, const Offset(1195 / 2, 270));
    });

    test('in a room, no taller than it, inside it, centred across', () {
      // Turned asama: the name 11 under the status bar (48 + 11 + 48 + 12),
      // a one-row strip (64.8) 11 under the card and 22 above the bottom.
      const room = Rect.fromLTRB(0, 119, 1195, 540 - 22 - 64.8 - 11);
      final card = _deck(const Size(1195, 540), room: room).card;
      expect(card.top, 119);
      expect(card.height, closeTo(room.height, 0.01));
      expect(card.width / card.height, closeTo(1195 / 540, 0.01));
      expect(card.center.dx, closeTo(1195 / 2, 0.01));
    });

    test('a room taller than the card leaves it centred', () {
      const room = Rect.fromLTRB(0, 119, 540, 1080);
      final plain = _deck(const Size(540, 1195)).card;
      expect(_deck(const Size(540, 1195), room: room).card, plain);
    });

    test('a card that fits but sits too low moves up into the room', () {
      // Upright, a room whose bottom cuts the centred card: it keeps its
      // size and rises until its bottom is the room's.
      final plain = _deck(const Size(540, 1195)).card;
      final room = Rect.fromLTRB(0, 119, 540, plain.bottom - 20);
      final card = _deck(const Size(540, 1195), room: room).card;
      expect(card.size, plain.size);
      expect(card.bottom, closeTo(room.bottom, 0.01));
    });

    test('the room is part of the geometry', () {
      const room = Rect.fromLTRB(0, 119, 1195, 442);
      expect(
        _deck(const Size(1195, 540), room: room),
        isNot(_deck(const Size(1195, 540))),
      );
    });
  });
}
