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
  });

  factory _MobileFace.of(
    Size size,
    ShellLockScreenSettings settings, {
    required bool padReserved,
  }) {
    final style = settings.clockStyle;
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
  }) {
    final sideMargin = tablet ? area.width * _tabletSideMargin : 0.0;
    var top = clockBottom + gap;
    var bottom = size.height * (tablet ? 0.92 : 0.7);
    var above = false;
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

  /// The share of a tablet's area notifications leave free on each side.
  static const double _tabletSideMargin = 0.08;

  /// The clock's centre as fractions of the area's width and the screen's
  /// height, as the settings keep it.
  (double, double) clockFractions(Size size) => (
    area.width > 0 ? (clock.center.dx - area.left) / area.width : 0.5,
    size.height > 0 ? clock.center.dy / size.height : 0.5,
  );
}
