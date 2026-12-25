import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/launcher/widgets/app_menu_panel.dart';
import 'package:denial_desktop/src/widgets/osk/osk_glyphs.dart' show OskGlyph;
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pixels of a picture to one of the screen's: enough for a small letter's
/// stroke to cover one whole.
const _ratio = 3.0;

/// One word, icon or field on the screen.
class _Thing {
  _Thing(this.name, this.rect, this.box, this.least, this.ink);

  final String name;
  final Rect rect;
  final RenderObject box;

  /// The contrast it must have.
  final double least;

  /// The colour it is written in, where it says one.
  final Color? ink;
}

/// Every word, icon and field drawn on [board] that cannot be read, with the
/// contrast it has. The board is drawn as it is and once more with them all
/// clear, so each is measured where it is painted: on the fill it lies on, on
/// the worst point of a gradient, and after every fade.
///
/// 3:1, but 1.8 for what is in a control that cannot be used now, and 2.3 for
/// the icon of a thing that is off ([ShellThemeData.inactiveInk]): the two
/// exemptions of the theme file's contract. Only what lies below a scope of
/// the checked theme counts, or [everything]; [only] picks things by name.
/// [least] is lower only for what lies on a wallpaper: no theme knows it.
Future<List<String>> unreadInks(
  WidgetTester tester,
  Finder board, {
  bool everything = false,
  double least = 3,
  bool Function(String name)? only,
}) async {
  final root = tester.renderObject<RenderRepaintBoundary>(board);
  final all = _things(root, everything: everything, least: least);
  final written = await _pixels(tester, root);
  final restore = [for (final thing in all) _clear(thing.box)];
  // Painted again without a frame: one could build a widget anew, and with
  // it what it writes.
  _paint(root);
  final bare = await _pixels(tester, root);
  for (final undo in restore) {
    undo();
  }
  _paint(root);
  return [
    for (final thing in all)
      if (only == null || only(thing.name)) ?_fault(thing, written, bare),
  ];
}

void _paint(RenderObject root) => root.owner!
  ..flushLayout()
  ..flushCompositingBits()
  ..flushPaint();

typedef _Picture = ({ByteData pixels, int width, int height});

Future<_Picture> _pixels(
  WidgetTester tester,
  RenderRepaintBoundary root,
) async => (await tester.runAsync(() async {
  final image = await root.toImage(pixelRatio: _ratio);
  final pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final picture = (pixels: pixels, width: image.width, height: image.height);
  image.dispose();
  return picture;
}))!;

Color _at(_Picture picture, int x, int y) {
  final at = (y * picture.width + x) * 4;
  return Color.fromARGB(
    255,
    picture.pixels.getUint8(at),
    picture.pixels.getUint8(at + 1),
    picture.pixels.getUint8(at + 2),
  );
}

String? _fault(_Thing thing, _Picture written, _Picture bare) {
  // As it came out: the strongest point, for the edges of a stroke are
  // always fainter. As it is meant: the ink on the worst point beneath it.
  var drawn = 0.0;
  var worst = double.infinity;
  var touched = false;
  final known = <int, double>{};
  for (
    var y = math.max(0, (thing.rect.top * _ratio).floor());
    y < math.min(written.height, (thing.rect.bottom * _ratio).ceil());
    y++
  ) {
    for (
      var x = math.max(0, (thing.rect.left * _ratio).floor());
      x < math.min(written.width, (thing.rect.right * _ratio).ceil());
      x++
    ) {
      final at = (y * written.width + x) * 4;
      if (written.pixels.getUint32(at) == bare.pixels.getUint32(at)) continue;
      touched = true;
      final under = _at(bare, x, y);
      drawn = math.max(drawn, shellContrast(_at(written, x, y), under));
      if (thing.ink case final ink?) {
        worst = math.min(
          worst,
          known[under.toARGB32()] ??= shellDrawnContrast(ink, under),
        );
      }
    }
  }
  final contrast = math.min(touched ? drawn : 1.0, worst);
  // A stroke thinner than a pixel is a little fainter than its ink.
  if (contrast >= thing.least * 0.97) return null;
  return '"${thing.name}" at ${thing.rect}: ${contrast.toStringAsFixed(2)}';
}

List<_Thing> _things(
  RenderRepaintBoundary root, {
  required bool everything,
  required double least,
}) {
  final things = <_Thing>[];
  final screen = Offset.zero & root.size;
  void visit(Element element, {required bool usable, required bool covered}) {
    final widget = element.widget;
    if (!_drawn(widget)) return;
    covered =
        covered ||
        widget is ShellTrustedControls ||
        widget is ShellCheckedControls ||
        widget is AppMenuPanel;
    if (widget is Semantics) {
      usable = switch (widget.properties.enabled) {
        null => usable,
        final enabled => enabled,
      };
    }
    void add(String name, Color? ink, RenderObject box) {
      if (!covered || box is! RenderBox || !box.attached || !box.hasSize) {
        return;
      }
      final rect = MatrixUtils.transformRect(
        box.getTransformTo(root),
        Offset.zero & box.size,
      ).intersect(screen);
      if (name.trim().isEmpty || rect.width < 3 || rect.height < 3) return;
      // Mostly scrolled out of its list, it is not there to be read now.
      final seen = _clip(box, root).intersect(rect);
      final whole = box.size.width * box.size.height;
      if (seen.width <= 0 ||
          seen.height <= 0 ||
          seen.width * seen.height < whole * 0.5) {
        return;
      }
      final off = ShellTheme.of(element).inactiveInk;
      things.add(
        _Thing(
          name,
          rect,
          box,
          !usable
              ? 1.8
              : ink == off && _isGlyph(name)
              ? 2.3
              : least,
          ink,
        ),
      );
    }

    switch (widget) {
      case RichText():
        final span = widget.text;
        final box = element.renderObject! as RenderParagraph;
        final one = span is TextSpan && (span.children ?? const []).isEmpty;
        // One line, or several: what a line has left of a row is no word.
        add(
          span.toPlainText(),
          one
              ? span.style?.color ?? DefaultTextStyle.of(element).style.color
              : null,
          box,
        );
        return;
      case OskGlyph():
        add('OskGlyph ${widget.shape.name}', widget.color, _painter(element));
        return;
      case ShellLineIcon():
        add('ShellLineIcon', widget.color, _painter(element));
        return;
      case EditableText():
        element.visitChildElements(
          (it) => visit(it, usable: usable, covered: covered),
        );
        return;
    }
    if (element.renderObject case final RenderEditable field
        when element is RenderObjectElement) {
      add('a field', field.text?.style?.color, field);
      return;
    }
    if ('${widget.runtimeType}' == '_PinDot') {
      add('a PIN dot', null, _painter(element));
      return;
    }
    element.visitChildElements(
      (it) => visit(it, usable: usable, covered: covered),
    );
  }

  find.byWidgetPredicate((widget) => true).evaluate().forEach((element) {
    if (element.renderObject == root && element is RenderObjectElement) {
      element.visitChildElements(
        (it) => visit(it, usable: true, covered: everything),
      );
    }
  });
  return things;
}

/// What the lists and panels round [box] leave of it, on [root].
Rect _clip(RenderBox box, RenderRepaintBoundary root) {
  var left = Offset.zero & root.size;
  RenderObject child = box;
  for (
    var parent = box.parent;
    parent != null && child != root;
    parent = parent.parent
  ) {
    if (parent.describeApproximatePaintClip(child) case final clip?) {
      left = left.intersect(
        MatrixUtils.transformRect(parent.getTransformTo(root), clip),
      );
    }
    if (parent == root) break;
    child = parent;
  }
  return left;
}

/// A letter of an icon font, not a word.
bool _isGlyph(String name) =>
    name.startsWith('OskGlyph') ||
    name == 'ShellLineIcon' ||
    (name.runes.length == 1 && name.runes.first >= 0xe000);

bool _drawn(Widget widget) => switch (widget) {
  final Opacity it => it.opacity > 0,
  final AnimatedOpacity it => it.opacity > 0,
  final FadeTransition it => it.opacity.value > 0,
  final Visibility it => it.visible,
  final Offstage it => !it.offstage,
  _ => true,
};

RenderObject _painter(Element element) {
  RenderObject? found;
  void visit(Element element) {
    if (found != null) return;
    if (element.renderObject case final RenderCustomPaint box
        when element is RenderObjectElement) {
      found = box;
      return;
    }
    element.visitChildElements(visit);
  }

  element.visitChildElements(visit);
  return found!;
}

/// Makes what [box] writes clear, without moving anything; returns what puts
/// it back.
VoidCallback _clear(RenderObject box) {
  switch (box) {
    case RenderParagraph():
      final text = box.text;
      box.text = _clearSpan(text);
      return () => box.text = text;
    case RenderEditable():
      final text = box.text;
      final cursor = box.cursorColor;
      if (text != null) box.text = _clearSpan(text);
      box.cursorColor = const Color(0x00000000);
      return () {
        box
          ..text = text
          ..cursorColor = cursor;
      };
    case RenderCustomPaint():
      final painter = box.painter;
      box.painter = null;
      return () => box.painter = painter;
  }
  throw StateError('$box writes nothing');
}

InlineSpan _clearSpan(InlineSpan span) => switch (span) {
  final TextSpan span => TextSpan(
    text: span.text,
    style: (span.style ?? const TextStyle()).copyWith(
      color: const Color(0x00000000),
      decorationColor: const Color(0x00000000),
      shadows: const [],
    ),
    children: span.children?.map(_clearSpan).toList(),
  ),
  final other => other,
};
