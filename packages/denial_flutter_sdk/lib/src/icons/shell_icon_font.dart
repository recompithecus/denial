import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

/// A TrueType font of icons: outline [i] of [glyphs] is the character
/// [first] + i, drawn over the whole em square, its top on the line's top.
///
/// The shell draws a theme's icons as text, as it draws its own. With Vulkan
/// the engine composes text and filled shapes straight to the screen, and
/// rasterizes a slice that strokes a path first; so its source says, and no
/// device has measured it yet. With GLES there is no such path.
abstract final class ShellIconFont {
  /// The first character: a private one.
  static const int first = 0xe000;

  static const int _unitsPerGrid = 200;
  static const int _em = 24 * _unitsPerGrid;

  static Uint8List of(List<List<List<Offset>>> glyphs) {
    final shapes = [
      // Glyph 0 stands for what a font does not have.
      _Glyph(const []),
      for (final outlines in glyphs) _Glyph(outlines),
    ];
    final glyf = _Bytes(), loca = _Bytes(), hmtx = _Bytes();
    for (final shape in shapes) {
      loca.u32(glyf.length);
      hmtx
        ..u16(_em)
        ..i16(shape.left);
      glyf.bytes(shape.write());
    }
    loca.u32(glyf.length);
    int of(int Function(_Glyph) value, int Function(int, int) pick) =>
        shapes.map(value).reduce(pick);
    final left = of((g) => g.left, math.min);
    final right = of((g) => g.right, math.max);
    final bottom = of((g) => g.bottom, math.min);
    final top = of((g) => g.top, math.max);

    final tables = <String, _Bytes>{
      'cmap': _cmap(glyphs.length),
      'glyf': glyf,
      'head': _Bytes()
        ..u32(0x00010000)
        ..u32(0x00010000)
        ..u32(0)
        ..u32(0x5f0f3cf5)
        ..u16(0x0003)
        ..u16(_em)
        ..zeros(16)
        ..i16(left)
        ..i16(bottom)
        ..i16(right)
        ..i16(top)
        ..u16(0)
        ..u16(1)
        ..i16(2)
        ..i16(1)
        ..i16(0),
      'hhea': _Bytes()
        ..u32(0x00010000)
        ..i16(_em)
        ..i16(0)
        ..i16(0)
        ..u16(_em)
        ..i16(left)
        ..i16(_em - right)
        ..i16(right)
        ..i16(1)
        ..zeros(14)
        ..u16(shapes.length),
      'hmtx': hmtx,
      'loca': loca,
      'maxp': _Bytes()
        ..u32(0x00010000)
        ..u16(shapes.length)
        ..u16(of((g) => g.points, math.max))
        ..u16(of((g) => g.contours.length, math.max))
        ..zeros(4)
        ..u16(2)
        ..zeros(16),
      'name': _name('Denial theme icons'),
      'post': _Bytes()
        ..u32(0x00030000)
        ..zeros(28),
    };
    return _file(tables);
  }

  /// One run of characters, in the format every reader has.
  static _Bytes _cmap(int count) {
    final last = first + count - 1;
    return _Bytes()
      ..u16(0)
      ..u16(1)
      ..u16(3)
      ..u16(1)
      ..u32(12)
      ..u16(4)
      ..u16(32)
      ..u16(0)
      ..u16(4)
      ..u16(4)
      ..u16(1)
      ..u16(0)
      ..u16(last)
      ..u16(0xffff)
      ..u16(0)
      ..u16(first)
      ..u16(0xffff)
      ..u16((1 - first) & 0xffff)
      ..u16(1)
      ..u16(0)
      ..u16(0);
  }

  static _Bytes _name(String family) {
    const ids = [1, 2, 4, 6];
    final texts = [family, 'Regular', family, family.replaceAll(' ', '')];
    final table = _Bytes()
      ..u16(0)
      ..u16(ids.length)
      ..u16(6 + 12 * ids.length);
    final strings = _Bytes();
    for (final (i, id) in ids.indexed) {
      table
        ..u16(3)
        ..u16(1)
        ..u16(0x409)
        ..u16(id)
        ..u16(2 * texts[i].length)
        ..u16(strings.length);
      texts[i].codeUnits.forEach(strings.u16);
    }
    return table..bytes(strings.done());
  }

  static Uint8List _file(Map<String, _Bytes> tables) {
    final power = tables.length.bitLength - 1;
    final file = _Bytes()
      ..u32(0x00010000)
      ..u16(tables.length)
      ..u16(16 << power)
      ..u16(power)
      ..u16(16 * tables.length - (16 << power));
    final body = _Bytes();
    final start = 12 + 16 * tables.length;
    tables.forEach((tag, table) {
      final bytes = table.done();
      final padded = Uint8List((bytes.length + 3) & ~3)..setAll(0, bytes);
      final words = ByteData.sublistView(padded);
      var sum = 0;
      for (var i = 0; i < padded.length; i += 4) {
        sum = (sum + words.getUint32(i)) & 0xffffffff;
      }
      tag.codeUnits.forEach(file.u8);
      file
        ..u32(sum)
        ..u32(start + body.length)
        ..u32(bytes.length);
      body.bytes(padded);
    });
    return (file..bytes(body.done())).done();
  }
}

class _Glyph {
  _Glyph(List<List<Offset>> outlines)
    : contours = [
        for (final outline in outlines)
          if (_whole(outline) case final contour when contour.length > 2)
            contour,
      ];

  /// Each contour's points, in the font's units, y up.
  final List<List<(int, int)>> contours;

  static List<(int, int)> _whole(List<Offset> outline) {
    final points = <(int, int)>[];
    for (final point in outline) {
      final whole = (
        (point.dx * ShellIconFont._unitsPerGrid).round(),
        ShellIconFont._em - (point.dy * ShellIconFont._unitsPerGrid).round(),
      );
      if (points.isEmpty || points.last != whole) points.add(whole);
    }
    if (points.length > 1 && points.first == points.last) points.removeLast();
    return points;
  }

  int _bound(int Function((int, int)) side, int Function(int, int) pick) =>
      contours.isEmpty
      ? 0
      : contours.expand((contour) => contour).map(side).reduce(pick);

  late final int left = _bound((p) => p.$1, math.min);
  late final int right = _bound((p) => p.$1, math.max);
  late final int bottom = _bound((p) => p.$2, math.min);
  late final int top = _bound((p) => p.$2, math.max);
  late final int points = contours.fold(0, (sum, c) => sum + c.length);

  Uint8List write() {
    if (contours.isEmpty) return Uint8List(0);
    final glyph = _Bytes()
      ..i16(contours.length)
      ..i16(left)
      ..i16(bottom)
      ..i16(right)
      ..i16(top);
    var end = -1;
    for (final contour in contours) {
      glyph.u16(end += contour.length);
    }
    glyph.u16(0);
    // Every point is on the outline, its place two bytes from the last's.
    for (var i = 0; i < points; i++) {
      glyph.u8(1);
    }
    for (final side in [((int, int) p) => p.$1, ((int, int) p) => p.$2]) {
      var last = 0;
      for (final point in contours.expand((contour) => contour)) {
        glyph.i16(side(point) - last);
        last = side(point);
      }
    }
    if (glyph.length.isOdd) glyph.u8(0);
    return glyph.done();
  }
}

/// Big-endian numbers, one after the other.
class _Bytes {
  final BytesBuilder _all = BytesBuilder(copy: false);

  int get length => _all.length;

  void u8(int value) => _all.addByte(value & 0xff);

  void u16(int value) {
    u8(value >> 8);
    u8(value);
  }

  void i16(int value) {
    RangeError.checkValueInInterval(value, -0x8000, 0x7fff);
    u16(value);
  }

  void u32(int value) {
    u16(value >> 16);
    u16(value);
  }

  void zeros(int count) => _all.add(Uint8List(count));

  void bytes(Uint8List bytes) => _all.add(bytes);

  Uint8List done() => _all.toBytes();
}
