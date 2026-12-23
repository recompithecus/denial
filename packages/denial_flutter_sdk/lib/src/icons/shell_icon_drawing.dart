import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// One icon of a theme: the shapes of an SVG file in the subset a theme may
/// use, read to numbers. Nothing of the file itself is kept or run: no
/// style, no link, no script, no reference.
///
/// The subset: a root `svg` with `viewBox="0 0 24 24"`, whose other
/// attributes are ignored, and in it only `path`, `circle`, `ellipse`,
/// `rect`, `line`, `polyline` and `polygon`, with their geometry and
/// `fill`, `stroke` and `opacity`. The colour and the stroke's width and
/// ends are the shell's. The apps read the same subset; `theme_icons/good`
/// and `theme_icons/bad` hold both to it.
class ShellIconDrawing {
  ShellIconDrawing._(this._shapes);

  final List<_Shape> _shapes;

  static const double grid = 24;
  static const int maximumBytes = 64 * 1024;
  static const int _maximumShapes = 32;
  static const int _maximumCommands = 1024;
  static const double _furthest = 100;

  static final RegExp _aside = RegExp(
    r'\s*(?:<!--[\s\S]*?-->|<\?xml[\s\S]*?\?>)|\s+',
  );
  static final RegExp _tag = RegExp(
    r'''<(/?)([A-Za-z]+)((?:\s+[A-Za-z][\w:.-]*\s*=\s*(?:"[^"<&]*"|'[^'<&]*'))*)\s*(/?)>''',
  );
  static final RegExp _attribute = RegExp(
    r'''([A-Za-z][\w:.-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  );

  /// Reads a file's [bytes]; a [FormatException] says why it is refused.
  factory ShellIconDrawing.read(List<int> bytes) {
    if (bytes.length > maximumBytes) {
      throw const FormatException('larger than 64 KiB');
    }
    if (bytes case [0xef, 0xbb, 0xbf, ...]) {
      throw const FormatException('starts with a byte order mark');
    }
    return ShellIconDrawing.parse(utf8.decode(bytes));
  }

  /// Reads [source]; a [FormatException] says why it is refused.
  factory ShellIconDrawing.parse(String source) {
    final shapes = <_Shape>[];
    var at = 0;
    var open = false;
    var closed = false;
    String? shapeOpen;
    var commands = 0;
    while (at < source.length) {
      if (_aside.matchAsPrefix(source, at) case final aside?) {
        at = aside.end;
        continue;
      }
      final tag = _tag.matchAsPrefix(source, at);
      if (tag == null || closed) {
        throw FormatException('not a plain shape at character $at');
      }
      at = tag.end;
      final name = tag[2]!;
      final end = tag[1]!.isNotEmpty;
      final empty = tag[4]!.isNotEmpty;
      final attributes = <String, String>{};
      for (final a in _attribute.allMatches(tag[3]!)) {
        if (attributes.containsKey(a[1])) {
          throw FormatException('"${a[1]}" twice on <$name>');
        }
        attributes[a[1]!] = a[2] ?? a[3]!;
      }
      if (!open) {
        if (name != 'svg' || end || empty) {
          throw const FormatException('the root is not an svg with shapes');
        }
        final box = _Numbers(attributes['viewBox'] ?? '').all();
        if (!listEquals(box, const [0, 0, grid, grid])) {
          throw const FormatException('the viewBox is not 0 0 24 24');
        }
        open = true;
      } else if (end) {
        if (name == shapeOpen) {
          shapeOpen = null;
        } else if (name == 'svg' && shapeOpen == null) {
          closed = true;
        } else {
          throw FormatException('</$name> closes nothing');
        }
      } else {
        if (shapeOpen != null) throw FormatException('$name inside a shape');
        if (shapes.length == _maximumShapes) {
          throw const FormatException('more than 32 shapes');
        }
        final shape = _Shape.read(name, attributes);
        commands += shape.commands.length;
        if (commands > _maximumCommands) {
          throw const FormatException('more than 1024 path commands');
        }
        shapes.add(shape);
        if (!empty) shapeOpen = name;
      }
    }
    if (!closed) throw const FormatException('the svg does not end');
    if (shapes.isEmpty) throw const FormatException('no shapes');
    return ShellIconDrawing._(shapes);
  }

  /// What was read, a line a shape, as `theme_icons/good` writes it.
  @visibleForTesting
  List<String> get lines => [
    for (final shape in _shapes)
      [
        [
          if (shape.stroked) 's',
          if (shape.filled) 'f',
          if (!shape.stroked && !shape.filled) '-',
        ].join(),
        _plain(shape.opacity),
        for (final (letter, numbers) in shape.commands) ...[
          letter,
          ...numbers.map(_plain),
        ],
      ].join(' '),
  ];

  static String _plain(double number) {
    final text = number.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
    return text == '-0' ? '0' : text;
  }

  /// The parts drawn at one opacity, each one stroke and one fill, so
  /// shapes that cross do not darken where they meet.
  late final List<({double opacity, Path? stroke, Path? fill})> _parts = () {
    final opacities = <double>{for (final shape in _shapes) shape.opacity};
    return [
      for (final opacity in opacities)
        (
          opacity: opacity,
          stroke: _joined((s) => s.stroked && s.opacity == opacity),
          fill: _joined((s) => s.filled && s.opacity == opacity),
        ),
    ];
  }();

  Path? _joined(bool Function(_Shape) take) {
    final chosen = _shapes.where(take);
    if (chosen.isEmpty) return null;
    final path = Path();
    for (final shape in chosen) {
      path.addPath(shape.path(), Offset.zero);
    }
    return path;
  }

  /// Draws into the square of [size] at the origin, [strokeWidth] in units
  /// of the 24 grid.
  void paint(
    Canvas canvas,
    double size,
    Color color, {
    required double strokeWidth,
  }) {
    canvas
      ..save()
      ..scale(size / grid);
    for (final part in _parts) {
      final ink = color.withValues(alpha: color.a * part.opacity);
      final both = part.stroke != null && part.fill != null && ink.a < 1;
      if (both) {
        canvas.saveLayer(
          const Rect.fromLTWH(-2, -2, grid + 4, grid + 4),
          Paint()..color = Color.fromRGBO(0, 0, 0, ink.a),
        );
      }
      final paint = Paint()
        ..isAntiAlias = true
        ..color = both ? ink.withValues(alpha: 1) : ink;
      if (part.fill case final fill?) canvas.drawPath(fill, paint);
      if (part.stroke case final stroke?) {
        canvas.drawPath(
          stroke,
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      if (both) canvas.restore();
    }
    canvas.restore();
  }
}

/// A path command with its numbers, made absolute only when it is drawn.
typedef _Command = (String, List<double>);

class _Shape {
  const _Shape(this.commands, this.stroked, this.filled, this.opacity);

  final List<_Command> commands;
  final bool stroked;
  final bool filled;
  final double opacity;

  static const _geometry = <String, Set<String>>{
    'path': {'d'},
    'circle': {'cx', 'cy', 'r'},
    'ellipse': {'cx', 'cy', 'rx', 'ry'},
    'rect': {'x', 'y', 'width', 'height', 'rx', 'ry'},
    'line': {'x1', 'y1', 'x2', 'y2'},
    'polyline': {'points'},
    'polygon': {'points'},
  };

  factory _Shape.read(String name, Map<String, String> attributes) {
    final geometry = _geometry[name];
    if (geometry == null) throw FormatException('<$name> is not allowed');
    for (final key in attributes.keys) {
      if (!geometry.contains(key) &&
          !const {'fill', 'stroke', 'opacity'}.contains(key)) {
        throw FormatException('"$key" on <$name> is not allowed');
      }
    }
    bool ink(String key, {required bool otherwise}) =>
        switch (attributes[key]) {
          null => otherwise,
          'none' => false,
          'currentColor' => true,
          _ => throw FormatException('$key is none or currentColor'),
        };
    double number(String key, [double otherwise = 0]) {
      final text = attributes[key];
      return text == null ? otherwise : _Numbers(text).only();
    }

    double length(String key) {
      final value = number(key);
      if (value < 0) throw FormatException('$key is negative');
      return value;
    }

    final opacity = number('opacity', 1);
    if (opacity < 0 || opacity > 1) {
      throw const FormatException('opacity is not from 0 to 1');
    }
    final stroked = ink('stroke', otherwise: true);
    final filled = ink('fill', otherwise: false);
    final commands = switch (name) {
      'path' => _Numbers(attributes['d'] ?? '').commands(),
      'circle' => _oval(number('cx'), number('cy'), length('r'), length('r')),
      'ellipse' => _oval(
        number('cx'),
        number('cy'),
        length('rx'),
        length('ry'),
      ),
      'rect' => _rect(
        number('x'),
        number('y'),
        length('width'),
        length('height'),
        length(attributes.containsKey('rx') ? 'rx' : 'ry'),
        length(attributes.containsKey('ry') ? 'ry' : 'rx'),
      ),
      'line' => <_Command>[
        ('M', [number('x1'), number('y1'), number('x2'), number('y2')]),
      ],
      _ => _points(attributes['points'] ?? '', close: name == 'polygon'),
    };
    return _Shape(commands, stroked, filled, opacity);
  }

  static List<_Command> _oval(double cx, double cy, double rx, double ry) => [
    ('M', [cx - rx, cy]),
    ('A', [rx, ry, 0, 1, 1, cx + rx, cy, rx, ry, 0, 1, 1, cx - rx, cy]),
    ('Z', const []),
  ];

  static List<_Command> _rect(
    double x,
    double y,
    double width,
    double height,
    double rx,
    double ry,
  ) {
    final right = x + width, bottom = y + height;
    final cx = math.min(rx, width / 2), cy = math.min(ry, height / 2);
    if (cx == 0 || cy == 0) {
      return [
        ('M', [x, y, right, y, right, bottom, x, bottom]),
        ('Z', const []),
      ];
    }
    return [
      ('M', [x + cx, y]),
      ('H', [right - cx]),
      ('A', [cx, cy, 0, 0, 1, right, y + cy]),
      ('V', [bottom - cy]),
      ('A', [cx, cy, 0, 0, 1, right - cx, bottom]),
      ('H', [x + cx]),
      ('A', [cx, cy, 0, 0, 1, x, bottom - cy]),
      ('V', [y + cy]),
      ('A', [cx, cy, 0, 0, 1, x + cx, y]),
      ('Z', const []),
    ];
  }

  static List<_Command> _points(String text, {required bool close}) {
    final points = _Numbers(text).all();
    if (points.length < 4 || points.length.isOdd) {
      throw const FormatException('points are not pairs');
    }
    return [('M', points), if (close) ('Z', const [])];
  }

  Path path() {
    final path = Path();
    var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
    // The last curve's control point, for S and T.
    double? cubicX, cubicY, quadX, quadY;
    for (final (letter, n) in commands) {
      final relative = letter == letter.toLowerCase();
      final kind = letter.toUpperCase();
      final step = _Numbers.counts[kind]!;
      if (kind == 'Z') {
        path.close();
        x = startX;
        y = startY;
        cubicX = cubicY = quadX = quadY = null;
        continue;
      }
      for (var i = 0; i < n.length; i += step) {
        final dx = relative ? x : 0.0, dy = relative ? y : 0.0;
        double? nextCubicX, nextCubicY, nextQuadX, nextQuadY;
        switch (kind) {
          case 'M' when i == 0:
            startX = x = n[0] + dx;
            startY = y = n[1] + dy;
            path.moveTo(x, y);
          case 'M' || 'L':
            path.lineTo(x = n[i] + dx, y = n[i + 1] + dy);
          case 'H':
            path.lineTo(x = n[i] + dx, y);
          case 'V':
            path.lineTo(x, y = n[i] + dy);
          case 'C' || 'S':
            final smooth = kind == 'S';
            final o = smooth ? i - 2 : i;
            final x1 = smooth ? 2 * x - (cubicX ?? x) : n[o] + dx;
            final y1 = smooth ? 2 * y - (cubicY ?? y) : n[o + 1] + dy;
            nextCubicX = n[o + 2] + dx;
            nextCubicY = n[o + 3] + dy;
            x = n[o + 4] + dx;
            y = n[o + 5] + dy;
            path.cubicTo(x1, y1, nextCubicX, nextCubicY, x, y);
          case 'Q':
            nextQuadX = n[i] + dx;
            nextQuadY = n[i + 1] + dy;
            path.quadraticBezierTo(
              nextQuadX,
              nextQuadY,
              x = n[i + 2] + dx,
              y = n[i + 3] + dy,
            );
          case 'T':
            nextQuadX = 2 * x - (quadX ?? x);
            nextQuadY = 2 * y - (quadY ?? y);
            path.quadraticBezierTo(
              nextQuadX,
              nextQuadY,
              x = n[i] + dx,
              y = n[i + 1] + dy,
            );
          case 'A':
            x = n[i + 5] + dx;
            y = n[i + 6] + dy;
            path.arcToPoint(
              Offset(x, y),
              radius: Radius.elliptical(n[i].abs(), n[i + 1].abs()),
              rotation: n[i + 2],
              largeArc: n[i + 3] == 1,
              clockwise: n[i + 4] == 1,
            );
        }
        cubicX = nextCubicX;
        cubicY = nextCubicY;
        quadX = nextQuadX;
        quadY = nextQuadY;
      }
    }
    return path;
  }
}

/// SVG's packed numbers: `1.5.5-2` is three, and an arc's two flags are one
/// digit each.
class _Numbers {
  _Numbers(this.text);

  final String text;
  int _at = 0;

  static const counts = <String, int>{
    'M': 2, 'L': 2, 'H': 1, 'V': 1, 'C': 6, 'S': 4, //
    'Q': 4, 'T': 2, 'A': 7, 'Z': 0,
  };
  static final RegExp _number = RegExp(
    r'[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?',
  );
  static final RegExp _gap = RegExp(r'[\s,]*');

  void _skip() => _at = _gap.matchAsPrefix(text, _at)!.end;

  bool get _done => _at >= text.length;

  double _take() {
    final match = _number.matchAsPrefix(text, _at);
    if (match == null) throw FormatException('not a number at $_at');
    _at = match.end;
    // `5.` is a number in SVG, and not in Dart.
    final value = double.parse(
      match[0]!.replaceFirst(RegExp(r'\.(?![0-9])'), ''),
    );
    if (!value.isFinite || value.abs() > ShellIconDrawing._furthest) {
      throw const FormatException('a number is out of range');
    }
    return value;
  }

  double only() {
    _skip();
    final value = _take();
    _skip();
    if (!_done) throw const FormatException('more than one number');
    return value;
  }

  List<double> all() {
    final numbers = <double>[];
    for (_skip(); !_done; _skip()) {
      numbers.add(_take());
    }
    return numbers;
  }

  List<_Command> commands() {
    final commands = <_Command>[];
    for (_skip(); !_done; _skip()) {
      final letter = text[_at++];
      final count = counts[letter.toUpperCase()];
      if (count == null) throw FormatException('no path command "$letter"');
      if (commands.isEmpty && letter.toUpperCase() != 'M') {
        throw const FormatException('a path starts with a move');
      }
      final numbers = <double>[];
      for (_skip(); !_done; _skip()) {
        final flag =
            letter.toUpperCase() == 'A' &&
            (numbers.length % 7 == 3 || numbers.length % 7 == 4);
        if (flag) {
          final digit = text[_at];
          if (digit != '0' && digit != '1') {
            throw const FormatException('an arc flag is 0 or 1');
          }
          _at++;
          numbers.add(digit == '1' ? 1 : 0);
        } else if (_number.matchAsPrefix(text, _at) == null) {
          break;
        } else {
          numbers.add(_take());
        }
      }
      if (count == 0
          ? numbers.isNotEmpty
          : numbers.isEmpty || numbers.length % count != 0) {
        throw FormatException('"$letter" has ${numbers.length} numbers');
      }
      commands.add((letter, numbers));
    }
    if (commands.isEmpty) throw const FormatException('an empty path');
    return commands;
  }
}
