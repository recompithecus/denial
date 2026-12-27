part of 'lock_screen_layer.dart';

/// How the PIN stage shares its room. The keypad gets its own first: every
/// key whole on the screen and large enough to tap, whatever a theme's
/// lengths and the reader's text size. The insets, the gaps, the title, the
/// message and the link share what is left. Where everything fits, nothing
/// gives way and each part is as the theme sets it.
class _PinFit {
  const _PinFit._({
    required this.hard,
    required this.soft,
    required this.width,
    required this.left,
    required this.compact,
    required this.keySize,
    required this.columnGap,
    required this.rowGap,
    required this.glyph,
    required this.glyphGap,
    required this.titleHeight,
    required this.titleGap,
    required this.dots,
    required this.dotsGap,
    required this.message,
    required this.padGap,
    required this.headFloor,
  });

  /// The fit of a stage [size] large, [docked] beside the face or not.
  factory _PinFit.of(
    BuildContext context,
    Size size, {
    required bool docked,
    required bool link,
  }) {
    final look = context.shellTokens.lock;
    final hard = MediaQuery.paddingOf(context);
    final soft = EdgeInsets.fromLTRB(
      math.max(hard.left, look.stageInsets.left),
      math.max(hard.top, look.stageInsets.top),
      math.max(hard.right, look.stageInsets.right),
      math.max(hard.bottom, look.stageInsets.bottom),
    );
    final room = hard.deflateSize(size);
    final themed = Size(
      size.width - soft.horizontal,
      size.height - soft.vertical,
    );
    final compact = themed.height < 600;
    final below = _under(compact) + _foot(compact);
    final titleLine = math.min(
      _leastTitle,
      MediaQuery.textScalerOf(context).scale(look.title.fontSize ?? 14) *
          (look.title.height ?? 1),
    );
    final linkFloor = link ? math.min(48.0, look.linkPadding.vertical) : 0.0;
    final firm = [look.dot, look.messageHeight];
    final gaps = [
      look.stageGlyph,
      look.stageGlyphGap,
      look.titleGap,
      look.dotsGap,
      if (docked) look.padGap,
    ];

    // The keys: as large as the theme's room gives them, smaller only where
    // the screen cannot hold them beside a least title, dots and message.
    var key = math
        .min(themed.width * 0.25, themed.height * 0.11)
        .clamp(64.0, 92.0)
        .toDouble();
    final beside =
        below +
        math.min(_leastHead, _sum(firm) + _sum(gaps) + titleLine + linkFloor);
    final rows = 4 + 3 * look.rowGap;
    if (key * rows + beside > room.height) {
      key = math.min(key, math.max(_leastKey, (room.height - beside) / rows));
    }
    key = math.min(key, math.min(room.width / 3, room.height / 4));
    var rowGap = key * look.rowGap;
    if (4 * key + 3 * rowGap + beside > room.height) {
      rowGap = math.max(0, (room.height - beside - 4 * key) / 3);
    }
    var columnGap = key * look.columnGap;
    if (3 * key + 2 * columnGap > room.width) {
      columnGap = math.max(0, (room.width - 3 * key) / 2);
    }

    // Across, the insets give the pad its width back.
    final padWidth = 3 * key + 2 * columnGap;
    var left = soft.left;
    var width = themed.width;
    if (width < padWidth) {
      final kept =
          (room.width - padWidth) / math.max(1, room.width - themed.width);
      left = hard.left + (soft.left - hard.left) * kept;
      width = padWidth;
    }

    // Down, what the pad leaves: the gaps and the glyph give way first,
    // then the dots and the message, then the title's text.
    final head = math.max(
      0.0,
      room.height - 4 * key - 3 * rowGap - below - linkFloor,
    );
    final lines = _share(firm, math.max(0, head - titleLine), most: 40);
    final spaces = _share(gaps, math.max(0, head - titleLine - _sum(lines)));
    final fixed = _sum(lines) + _sum(spaces);
    return _PinFit._(
      hard: hard,
      soft: soft,
      width: width,
      left: left,
      compact: compact,
      keySize: key,
      columnGap: columnGap,
      rowGap: rowGap,
      glyph: spaces[0],
      glyphGap: spaces[1],
      titleHeight: math.max(titleLine, head - fixed),
      titleGap: spaces[2],
      dots: lines[0],
      dotsGap: spaces[3],
      message: lines[1],
      padGap: docked ? spaces[4] : 0,
      headFloor: math.min(_leastHead, fixed + titleLine),
    );
  }

  /// The least a key shrinks to on a screen that holds four rows of them.
  static const double _leastKey = 48;

  /// What the title, dots, message and link get before the keys grow past
  /// [_leastKey], and the title's own part of it.
  static const double _leastHead = 108;
  static const double _leastTitle = 28;

  /// The pad to the link, and the link to the stage's foot.
  static double _under(bool compact) => compact ? 10 : 22;
  static double _foot(bool compact) => compact ? 4 : 10;

  /// The screen's own insets, which nothing enters, and the theme's.
  final EdgeInsets hard;
  final EdgeInsets soft;

  /// The column's place and width across.
  final double left;
  final double width;
  final bool compact;
  final double keySize;
  final double columnGap;
  final double rowGap;
  final double glyph;
  final double glyphGap;

  /// The most the title takes; longer, it is drawn smaller.
  final double titleHeight;
  final double titleGap;
  final double dots;
  final double dotsGap;
  final double message;
  final double padGap;

  /// What the parts above the pad keep from a link that wants it all.
  final double headFloor;

  double get under => _under(compact);
  double get foot => _foot(compact);
  double get padHeight => 4 * keySize + 3 * rowGap;

  /// The highest the pad's top can be in a stage [height] tall whose link
  /// is [linkHeight] at most.
  double padTop(double height, double linkHeight) {
    final rest = height - hard.vertical - padHeight - under - foot;
    final link = math.min(linkHeight, math.max(0, rest - headFloor));
    return height - soft.bottom - foot - link - under - padHeight;
  }

  static double _sum(List<double> parts) =>
      parts.fold(0, (sum, part) => sum + part);

  /// [parts] as they are when they fit [room]; else the largest are cut,
  /// all to one length and to [most], until they do.
  static List<double> _share(
    List<double> parts,
    double room, {
    double most = double.infinity,
  }) {
    if (_sum(parts) <= room) return parts;
    var cap = 0.0;
    var left = room;
    final sorted = [...parts]..sort();
    for (final (index, part) in sorted.indexed) {
      cap = left / (sorted.length - index);
      if (part > cap) break;
      left -= part;
    }
    return [for (final part in parts) math.min(part, math.min(cap, most))];
  }
}

/// The parts of the PIN stage, from the top.
enum _PinPart { head, pad, link }

/// Places the stage's parts as a column: the pad and the link at the foot,
/// the rest above, with the free height shared as spacers would.
class _PinStageLayout extends MultiChildLayoutDelegate {
  _PinStageLayout(this.fit, {required this.docked});

  final _PinFit fit;
  final bool docked;

  @override
  void performLayout(Size size) {
    final pad = layoutChild(_PinPart.pad, const BoxConstraints());
    final below = fit.under + fit.foot;
    final rest = math.max(
      0.0,
      size.height - fit.hard.vertical - pad.height - below,
    );
    final link = hasChild(_PinPart.link)
        ? layoutChild(
            _PinPart.link,
            BoxConstraints(
              maxWidth: fit.width,
              maxHeight: math.max(0, rest - fit.headFloor),
            ),
          )
        : Size.zero;
    final gap = math.min(fit.padGap, rest - link.height);
    final head = layoutChild(
      _PinPart.head,
      BoxConstraints(
        maxWidth: fit.width,
        maxHeight: math.max(0, rest - link.height - gap),
      ),
    );

    final content =
        head.height + gap + pad.height + fit.under + link.height + fit.foot;
    var top = fit.soft.top;
    var free = size.height - fit.soft.vertical - content;
    if (free < 0) {
      // The theme's insets give way, down to the screen's own.
      final yielding = fit.soft.vertical - fit.hard.vertical;
      final share = yielding > 0 ? math.min(1.0, -free / yielding) : 1.0;
      top -= (fit.soft.top - fit.hard.top) * share;
      free = 0;
    }
    // Docked, the title and dots sit just above the keys.
    final above = fit.compact || docked ? 1 : 3;
    final between = docked
        ? 0
        : fit.compact
        ? 1
        : 2;
    final share = free / (above + between);
    var y = top + share * above;
    void place(_PinPart part, Size child) => positionChild(
      part,
      Offset(fit.left + (fit.width - child.width) / 2, y),
    );
    place(_PinPart.head, head);
    y += head.height + gap + share * between;
    place(_PinPart.pad, pad);
    y += pad.height + fit.under;
    if (hasChild(_PinPart.link)) place(_PinPart.link, link);
  }

  @override
  bool shouldRelayout(covariant _PinStageLayout oldDelegate) =>
      oldDelegate.fit != fit || oldDelegate.docked != docked;
}
