part of 'lock_screen_layer.dart';

/// Where the mobile lock face lays out its clock and notifications. A phone
/// and a portrait tablet keep the clock near the top, centred. A landscape
/// tablet keeps a third for the PIN pad on the side the user chose and puts
/// the clock where the user placed it in the rest, at the tablet's own size.
class _MobileFace {
  const _MobileFace._({
    required this.area,
    required this.pad,
    required this.clock,
    required this.scale,
    required this.scaleAlignment,
    required this.detailsAbove,
    required this.tablet,
    this.centred,
    this.split = false,
    this.baseline,
    this.timeSize,
    this.statusBottom = 0.0,
  });

  /// [look] and [text] set a phone's face from the theme's lock tokens;
  /// without them it is Denial's.
  factory _MobileFace.of(
    Size size,
    ShellLockScreenSettings settings, {
    required bool padReserved,
    ShellLockTokens look = ShellLockTokens.denial,
    _FaceText? text,
  }) {
    final style = settings.clockStyle;
    final centred = look.centredFace;
    if (!isTablet(size) && centred != null && text != null) {
      return style == LockClockStyle.classic
          ? _MobileFace._centred(size, settings, centred, text)
          : _MobileFace._phone(size, settings, centred, text);
    }
    if (!isTablet(size)) {
      final (top, height, alignment) = switch (style) {
        LockClockStyle.classic => (
          math.max(48.0, size.height * 0.25 - 96.0),
          math.min(250.0, size.height * 0.34),
          Alignment.center,
        ),
        LockClockStyle.editorial => (
          math.max(78.0, size.height * 0.095),
          math.min(365.0, size.height * 0.27),
          Alignment.topLeft,
        ),
        LockClockStyle.stacked => (
          math.max(82.0, size.height * 0.10),
          math.min(410.0, size.height * 0.34),
          Alignment.topCenter,
        ),
        LockClockStyle.compact || LockClockStyle.mono => (
          math.max(92.0, size.height * 0.115),
          math.min(340.0, size.height * 0.25),
          Alignment.topCenter,
        ),
      };
      return _MobileFace._(
        area: Offset.zero & size,
        pad: null,
        clock: Rect.fromLTWH(0, top, size.width, height),
        scale: settings.clockScale,
        scaleAlignment: alignment,
        detailsAbove: style == LockClockStyle.classic ? _detailsAbove : 0.0,
        tablet: false,
      );
    }
    return _MobileFace.tablet(
      size,
      padSide: settings.tabletPadSide,
      padReserved: padReserved,
      clockX: settings.tabletClockX,
      clockY: settings.tabletClockY,
      scale: settings.tabletClockScale,
      clockScale: settings.clockScale,
      style: style,
    );
  }

  factory _MobileFace.tablet(
    Size size, {
    required LockPadSide padSide,
    required bool padReserved,
    required double clockX,
    required double clockY,
    required double scale,
    double clockScale = 1.0,
    LockClockStyle style = LockClockStyle.classic,
  }) {
    final third = size.width / 3;
    final pad = !padReserved
        ? null
        : padSide == LockPadSide.left
        ? Rect.fromLTWH(0, 0, third, size.height)
        : Rect.fromLTWH(size.width - third, 0, third, size.height);
    final area = pad == null
        ? Offset.zero & size
        : padSide == LockPadSide.left
        ? Rect.fromLTRB(third, 0, size.width, size.height)
        : Rect.fromLTRB(0, 0, size.width - third, size.height);
    final layoutScale = scale
        .clamp(
          ShellLockScreenSettings.minimumTabletClockScale,
          ShellLockScreenSettings.maximumTabletClockScale,
        )
        .toDouble();
    final userScale = clockScale.clamp(0.65, 1.4).toDouble();
    final s = layoutScale * userScale;
    // Classic stretches its time upward above the box (reserve = block.height);
    // the other faces fit all rows inside their box, so each gets a box sized
    // to match Classic's visual footprint.
    final block = switch (style) {
      LockClockStyle.classic => Size(
        math.min(area.width, _tabletClockWidth),
        math.min(250.0, size.height * 0.34),
      ),
      LockClockStyle.editorial => Size(
        math.min(area.width, 520.0),
        math.min(360.0, size.height * 0.42),
      ),
      LockClockStyle.stacked => Size(
        math.min(area.width, _tabletClockWidth),
        math.min(370.0, size.height * 0.44),
      ),
      LockClockStyle.compact => Size(
        math.min(area.width, 580.0),
        math.min(340.0, size.height * 0.40),
      ),
      LockClockStyle.mono => Size(
        math.min(area.width, 620.0),
        math.min(340.0, size.height * 0.40),
      ),
    };
    final detailsAbove = style == LockClockStyle.classic ? _detailsAbove : 0.0;
    final halfWidth = block.width * s / 2;
    final halfHeight = block.height * s / 2;
    final x = _within(
      area.left + clockX * area.width,
      area.left + halfWidth,
      area.right - halfWidth,
    );
    // The lock glyph keeps the top; the date and battery row sit above
    // the time on the classic clock.
    final y = _within(
      clockY * size.height,
      size.height / 16 + 30.0 + detailsAbove * s + halfHeight,
      size.height * 0.95 - halfHeight,
    );
    return _MobileFace._(
      area: area,
      pad: pad,
      clock: Rect.fromCenter(
        center: Offset(x, y),
        width: block.width,
        height: block.height,
      ),
      scale: s,
      scaleAlignment: Alignment.center,
      detailsAbove: detailsAbove,
      tablet: true,
    );
  }

  /// A phone's face for a style the centred face does not set: its block
  /// as Denial places it, in the left half when turned and split.
  factory _MobileFace._phone(
    Size size,
    ShellLockScreenSettings settings,
    ShellLockCentredFace centred,
    _FaceText text,
  ) {
    final face = _MobileFace.of(size, settings, padReserved: false);
    final split = centred.turnedSplit && size.width > size.height;
    return _MobileFace._(
      area: face.area,
      pad: null,
      clock: split
          ? Rect.fromLTWH(0, face.clock.top, size.width / 2, face.clock.height)
          : face.clock,
      scale: face.scale,
      scaleAlignment: face.scaleAlignment,
      detailsAbove: face.detailsAbove,
      tablet: false,
      centred: centred,
      split: split,
      statusBottom: text.statusBottom,
    );
  }

  /// The classic clock set from fixed steps ([ShellLockCentredFace]): the
  /// date at its top, the gap, then the time's digits, at the size Denial
  /// gives the time upright. Turned and split, the date, gap and digits
  /// centre in the left half between the status row and the margin.
  factory _MobileFace._centred(
    Size size,
    ShellLockScreenSettings settings,
    ShellLockCentredFace centred,
    _FaceText text,
  ) {
    final turned = size.width > size.height;
    final split = turned && centred.turnedSplit;
    final column = split
        ? Rect.fromLTWH(0, 0, size.width / 2, size.height)
        : Offset.zero & size;
    // The time keeps at least half of its column, whatever the margin.
    final margin = math.min(centred.margin, column.width / 4);
    // The block Denial gives the classic clock upright, inside the clock
    // block's padding.
    var timeSize = HomeClockWidget.classicTimeSize(
      Size(
        size.shortestSide - 2 * _blockInset,
        math.min(250.0, size.longestSide * 0.34),
      ),
    );
    // The time keeps [ShellLockCentredFace.margin] each side: wider, its
    // size shrinks; its glyphs never narrow.
    final inner = column.width - 2 * margin;
    var line = text.time(timeSize);
    if (line.width > inner && line.width > 0) {
      timeSize *= inner / line.width;
      line = text.time(timeSize);
    }
    // Denial's date is one line as tall as its size, which follows the time.
    final dateLine =
        text.dateLine ??
        (15 * (timeSize / 58).clamp(0.9, 1.28)).clamp(13.0, 19.0).toDouble();
    final digits = dateLine + centred.dateGap + line.digits;
    final dateTop = turned
        ? text.statusBottom +
              (size.height - margin - text.statusBottom - digits) / 2
        : centred.dateTop;
    final baseline = dateTop + digits;
    // The time lays out at half its grown line, its baseline half way down
    // its own; the clock widget centres that box in the block.
    final boxTop = baseline - line.baseline / _timeStretch;
    final boxHeight = line.height / _timeStretch;
    final blockHeight = boxHeight / (1 - 2 * _clockPadShare) + 1.0;
    // The block's inset and the clock's own padding take the rest of the
    // margin.
    final blockWidth = math.min(
      column.width,
      inner / (1 - 2 * _clockPadShare) + 2 * _blockInset,
    );
    return _MobileFace._(
      area: Offset.zero & size,
      pad: null,
      clock: Rect.fromCenter(
        center: Offset(column.center.dx, boxTop + boxHeight / 2),
        width: blockWidth,
        height: blockHeight,
      ),
      scale: settings.clockScale,
      scaleAlignment: Alignment.center,
      detailsAbove: _detailsAbove,
      tablet: false,
      centred: centred,
      split: split,
      baseline: baseline,
      timeSize: timeSize,
      statusBottom: text.statusBottom,
    );
  }

  /// The mobile clock block's padding each side ([_LockClockBlock]).
  static const double _blockInset = 24.0;

  /// The classic clock's own padding, a share of its box each side.
  static const double _clockPadShare = 0.035;

  /// How much taller the phone's time is set ([_LockClockBlock]).
  static const double _timeStretch = 2.0;

  /// A landscape screen whose shorter side is a tablet's.
  static bool isTablet(Size size) =>
      size.width > size.height && size.shortestSide >= 600.0;

  /// The tablet clock block's width before scaling: wide enough for the
  /// time and date at any size.
  static const double _tabletClockWidth = 480.0;

  /// About how far the date and battery row reach above the time block.
  static const double _detailsAbove = 90.0;

  static double _within(double value, double low, double high) =>
      low > high ? (low + high) / 2 : value.clamp(low, high).toDouble();

  /// Where the clock and notifications go: the whole screen, or the part
  /// beside the PIN pad.
  final Rect area;

  /// The PIN pad's third, when the lock keeps one.
  final Rect? pad;

  /// The time block before [scale], which scales it about [scaleAlignment].
  final Rect clock;
  final double scale;
  final Alignment scaleAlignment;
  final double detailsAbove;
  final bool tablet;

  /// The theme's centred face, when it sets one.
  final ShellLockCentredFace? centred;

  /// Turned: the clock in the left half, the notifications in the right.
  final bool split;

  /// The centred classic time's baseline, and its size.
  final double? baseline;
  final double? timeSize;

  /// The bottom of the status row with the lock glyph in it.
  final double statusBottom;

  /// Where the time stops: its baseline when known, else the block's foot.
  double get timeBottom => baseline ?? clockBottom;

  double get clockBottom {
    final anchorY = clock.top + clock.height * (scaleAlignment.y + 1.0) / 2.0;
    return anchorY + (clock.bottom - anchorY) * scale;
  }

  /// The top of the date and battery row above the time.
  double get clockReach {
    final anchorY = clock.top + clock.height * (scaleAlignment.y + 1.0) / 2.0;
    return anchorY - (anchorY - clock.top) * scale - detailsAbove * scale;
  }

  /// Where notifications go, and whether that is above the clock. A
  /// phone's go under the clock, down to the fingerprint ring. A tablet's
  /// take the area narrowed on both sides, under the clock down to near the
  /// bottom, or above it when more room is there.
  (Rect, bool) notifications(
    Size size, {
    required double gap,
    required EdgeInsets padding,
    ShellLockTokens look = ShellLockTokens.denial,
    double cardMargin = 0.0,
  }) {
    final centred = this.centred;
    if (centred != null && split) {
      // The right half; the cards' own margin stays on the right only.
      final top = statusBottom + centred.turnedNotesTop;
      return (
        Rect.fromLTRB(
          math.max(padding.left, size.width / 2 - cardMargin),
          top,
          size.width - padding.right,
          math.max(
            top,
            // Above the shortcut in its corner.
            size.height - math.max(centred.margin, _LockShortcuts.reach),
          ),
        ),
        false,
      );
    }
    var sideMargin = tablet ? area.width * _tabletSideMargin : 0.0;
    final baseline = this.baseline;
    var top = centred != null && baseline != null
        ? baseline + centred.notesGap
        : clockBottom + gap;
    final clear = size.height - _LockShortcuts.reach;
    final phoneBottom = size.height * look.notesBottomShare;
    var bottom = tablet
        ? math.min(size.height * 0.92, clear)
        // A theme's cards reach further down, as far as the shortcuts.
        : identical(look, ShellLockTokens.denial)
        ? phoneBottom
        : math.min(phoneBottom + look.notesOverrun, clear);
    // Whatever a theme sets, the swipe from the screen's foot is not the
    // cards' to scroll: it asks for the PIN.
    if (!tablet && !identical(look, ShellLockTokens.denial)) {
      top = math.min(top, bottom);
    }
    var above = false;
    if (tablet &&
        !identical(look, ShellLockTokens.denial) &&
        bottom - top < _leastCards) {
      // On a low screen not one of a theme's taller cards goes above the
      // shortcuts: they go between them, as far down as without.
      sideMargin = math.max(sideMargin, _LockShortcuts.sideReach - cardMargin);
      bottom = size.height * 0.92;
    }
    if (tablet) {
      final aboveTop = size.height / 16 + 30.0;
      final aboveBottom = clockReach - gap;
      if (aboveBottom - aboveTop > bottom - top) {
        above = true;
        top = aboveTop;
        bottom = aboveBottom;
      }
    }
    return (
      Rect.fromLTRB(
        math.max(padding.left, area.left + sideMargin),
        top,
        math.min(size.width - padding.right, area.right - sideMargin),
        math.max(top, bottom),
      ),
      above,
    );
  }

  /// About a card with its line of actions.
  static const double _leastCards = 180.0;

  /// The share of a tablet's area notifications leave free on each side.
  static const double _tabletSideMargin = 0.08;

  /// The clock's centre as fractions of the area's width and the screen's
  /// height, as the settings keep it.
  (double, double) clockFractions(Size size) => (
    area.width > 0 ? (clock.center.dx - area.left) / area.width : 0.5,
    size.height > 0 ? clock.center.dy / size.height : 0.5,
  );
}

/// What the centred face measures to place the clock: the date's line,
/// the time's line at a size, and the status row's foot.
class _FaceText {
  const _FaceText({
    required this.date,
    required this.dateLine,
    required this.time,
    required this.statusBottom,
  });

  /// The theme's for [look]: its `lockDate` role when [look] reads it.
  factory _FaceText.of(
    BuildContext context,
    ShellLockTokens look,
    StatusRowPlace statusRow,
  ) {
    final inherited = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    final date = look.dateFromRole ? context.shellTheme.text.lockDate : null;
    double? dateLine;
    if (date != null) {
      final painter = TextPainter(
        text: TextSpan(text: '0', style: inherited.merge(date)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      dateLine = painter.height;
      painter.dispose();
    }
    return _FaceText(
      date: date,
      dateLine: dateLine,
      // The widest time: tabular figures make every hour and minute as
      // wide, and a two-digit hour is the wider in 12-hour time.
      time: (size) => HomeClockWidget.classicTimeLine(
        size,
        text: localizedTime(context, DateTime(2000, 1, 1, 22, 58)),
        stretch: _MobileFace._timeStretch,
        inherited: inherited,
        textScaler: scaler,
      ),
      statusBottom: _LockGlyph.statusRowBottom(context, look, statusRow),
    );
  }

  /// The date's style, or null for Denial's.
  final TextStyle? date;

  /// The date's line height; null for Denial's date.
  final double? dateLine;
  final ({double height, double baseline, double digits, double width})
  Function(double)
  time;
  final double statusBottom;
}
