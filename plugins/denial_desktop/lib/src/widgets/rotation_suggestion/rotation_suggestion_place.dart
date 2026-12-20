import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

// Where the rotate button goes: the mock-up's placement rule
// (rotate-button mock-up, mock/js/model.js), ported as it is, then carried
// from the panel into the layout the shell draws.
//
// q: how the phone body is turned, in quarter turns clockwise as the person
//    holding it sees it (0 upright, 1 turned right, 2 upside down, 3 left).
// s: how the screen's layout is turned inside the panel, quarter turns
//    clockwise (0 portrait, 1 and 3 landscape, 2 upside down).
// The layout is upright for the person when (s + q) % 4 == 0.
//
// Denial counts its output transform the other way (Wayland's
// counter-clockwise turns): a layout held at transform n is s = -n, and a
// phone whose sensor asks for transform n is turned q = n.

/// The layout turn [s] for Denial's output transform in quarter turns.
int layoutTurnOf(int transform) => (4 - transform) % 4;

/// The phone turn [q] for the transform Denial's sensor asks for.
int phoneTurnOf(int transform) => transform % 4;

/// The screen turn that makes the layout upright for a phone turned [q].
int wanted(int q) => (4 - q) % 4;

/// Shortest turn from [a] to [b] in quarter turns: 1, -1 or 2 (0 when equal).
int shortest(int a, int b) {
  final d = (b - a) % 4;
  return d == 3 ? -1 : d;
}

typedef _Vector = (double, double);

_Vector _ccw(_Vector v) => (v.$2, -v.$1);
_Vector _cw(_Vector v) => (-v.$2, v.$1);

_Vector _turnTimes(_Vector v, int n, _Vector Function(_Vector) f) {
  for (var i = 0; i < n % 4; i++) {
    v = f(v);
  }
  return v;
}

/// The corner the button sits in, as a panel-space sign pair: the bottom
/// right corner as the person holding a phone turned [q] sees it.
_Vector _cornerSign(int q) => _turnTimes((1, 1), q, _ccw);

/// A spot in the panel and the button's turn there, in degrees.
@immutable
class PanelPlace {
  const PanelPlace(this.x, this.y, this.deg);

  final double x;
  final double y;
  final double deg;
}

/// Where the button's centre goes in a [w] x [h] panel, and its turn in
/// degrees. [kb]: the keyboard's thickness at the layout's bottom (0 when
/// closed). [edge]: the corner's inset from both edges; [disc]: the disc.
PanelPlace place({
  required int q,
  required int s,
  required double w,
  required double h,
  required double disc,
  required double edge,
  double kb = 0,
}) {
  final (sx, sy) = _cornerSign(q);
  final r = disc / 2;
  var x = w / 2 + sx * (w / 2 - edge - r);
  var y = h / 2 + sy * (h / 2 - edge - r);
  if (kb > 0) {
    // The keyboard lies along the layout's bottom; in the panel that side
    // is (0, 1) turned with the layout. A corner on that side moves off
    // the keys.
    final (kx, ky) = _turnTimes((0, 1), s, _cw);
    if (ky != 0 && ky == sy) y -= sy * kb;
    if (kx != 0 && kx == sx) x -= sx * kb;
  }
  return PanelPlace(x, y, -90.0 * q);
}

/// Which way the glyph's arrows run: the way the screen will turn,
/// 1 clockwise or -1.
int turnSign({required int q, required int s}) =>
    shortest(s, wanted(q)) < 0 ? -1 : 1;

/// The button in the layout the shell draws: its centre, and its turn in
/// radians so the glyph is upright for the person holding the phone.
@immutable
class SuggestionPlace {
  const SuggestionPlace({
    required this.center,
    required this.turn,
    required this.sign,
    required this.landscape,
  });

  final Offset center;
  final double turn;

  /// The way the glyph's arrows run, 1 clockwise or -1.
  final int sign;

  /// The offered layout is landscape.
  final bool landscape;

  @override
  bool operator ==(Object other) =>
      other is SuggestionPlace &&
      other.center == center &&
      other.turn == turn &&
      other.sign == sign &&
      other.landscape == landscape;

  @override
  int get hashCode => Object.hash(center, turn, sign, landscape);
}

/// [degrees] as the same turn in (-180, 180].
double _shortestDegrees(double degrees) {
  final turn = degrees % 360;
  return turn > 180 ? turn - 360 : turn;
}

/// The button's place in a [layout]-sized view held at Denial's transform
/// [held], on a phone whose sensor asks for transform [offered].
/// [keyboard]: the keyboard's height at the layout's bottom, 0 when closed.
SuggestionPlace placeInLayout({
  required int held,
  required int offered,
  required Size layout,
  required double disc,
  required double edge,
  double keyboard = 0,
}) {
  final q = phoneTurnOf(offered);
  final s = layoutTurnOf(held);
  final panel = s.isOdd ? layout.flipped : layout;
  final spot = place(
    q: q,
    s: s,
    w: panel.width,
    h: panel.height,
    disc: disc,
    edge: edge,
    kb: keyboard,
  );
  // The layout is the panel turned s quarter turns clockwise, so a panel
  // point is in the layout turned back as many times.
  final relative = _turnTimes(
    (spot.x - panel.width / 2, spot.y - panel.height / 2),
    s,
    _ccw,
  );
  return SuggestionPlace(
    center: Offset(
      layout.width / 2 + relative.$1,
      layout.height / 2 + relative.$2,
    ),
    turn: _shortestDegrees(spot.deg - 90.0 * s) * math.pi / 180,
    sign: turnSign(q: q, s: s),
    landscape: wanted(q).isOdd,
  );
}
