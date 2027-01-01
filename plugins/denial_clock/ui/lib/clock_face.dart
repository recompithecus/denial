import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart'
    show ShellTransparencyMode;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart' show LockClockStyle;
import 'package:denial_flutter_sdk/shell_color_scheme.dart'
    show ShellColorScheme;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:denial_flutter_sdk/applications.dart';

export 'package:denial_flutter_sdk/applications.dart' show HomeClockPart;

part 'clock_grow_up.dart';
part 'home_clock_faces.dart';
part 'lock_clock_faces.dart';

class HomeClockWidget extends StatelessWidget {
  const HomeClockWidget({
    super.key,
    required this.clock,
    this.style = LockClockStyle.classic,
    this.showStatus = true,
    this.timeStretch = 1.0,
    this.detailsAbove = false,
    this.leftAligned = false,
    this.centeredBlock = false,
    this.dateColor = ShellMediaColors.lightForegroundSecondary,
    this.caption,
    this.parts = const {
      HomeClockPart.time,
      HomeClockPart.date,
      HomeClockPart.status,
    },
    this.timeSize,
    this.dateStyle,
    this.dateGap,
  });

  /// The classic time's size in a box of [box]: what it takes when
  /// [timeSize] is null.
  static double classicTimeSize(Size box) => math
      .min(box.width * 0.36, box.height * 0.42)
      .clamp(46.0, 124.0)
      .toDouble();

  /// The classic time's digits over its font size: Roboto Flex's capital
  /// height (1456 of 2048 units), which its lining figures share.
  static const double timeDigitShare = 1456 / 2048;

  /// The classic time [text] at [timeSize], set [stretch] times larger as
  /// [timeStretch] sets it: the height and baseline its line lays out with
  /// (half of them stand above its box once it grows), its digits' height
  /// once grown, and its width. [inherited] is the text style around it.
  static ({double height, double baseline, double digits, double width})
  classicTimeLine(
    double timeSize, {
    String text = '0',
    double stretch = 1.0,
    TextStyle? inherited,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final style = _timeStyle(timeSize, stretch);
    final painter = TextPainter(
      text: TextSpan(text: text, style: inherited?.merge(style) ?? style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final line = (
      height: painter.height,
      baseline: painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      ),
      digits: timeDigitShare * textScaler.scale(style.fontSize!),
      width: painter.width,
    );
    painter.dispose();
    return line;
  }

  final HomeClockInfo clock;
  final LockClockStyle style;
  final bool showStatus;

  /// Sets the time this many times taller, growing upward from its baseline.
  /// Layout is unchanged: the bottom of the time stays put.
  final double timeStretch;

  /// Sets the status row and the date above the time, the status row on top,
  /// riding on top of a stretched time.
  final bool detailsAbove;

  /// Aligns horizontal clock styles to the start edge (e.g. desktop lock).
  final bool leftAligned;

  /// Centers the whole block inside its container (e.g. draggable tablet lock
  /// clock) while keeping internal text alignment intact.
  final bool centeredBlock;
  final Color dateColor;

  /// A line over the date, part of the date.
  final String? caption;

  /// Parts to paint. The others keep their space, so two faces with
  /// complementary parts stack into one clock.
  final Set<HomeClockPart> parts;

  /// Classic: the time's size; null takes [classicTimeSize] of the box.
  final double? timeSize;

  /// Classic: the date's size, weight and line height; null scales them
  /// with the time. [dateColor] stays its ink.
  final TextStyle? dateStyle;

  /// Classic, details above: the date to the top of the time's digits;
  /// null puts a gap scaled with the time above the time's line.
  final double? dateGap;

  @override
  Widget build(BuildContext context) {
    switch (style) {
      case LockClockStyle.editorial:
        return _EditorialClockFace(
          clock: clock,
          showStatus: showStatus,
          caption: caption,
          parts: parts,
          centeredBlock: centeredBlock,
        );
      case LockClockStyle.stacked:
        return _StackedClockFace(
          clock: clock,
          showStatus: showStatus,
          detailsAbove: detailsAbove,
          caption: caption,
          parts: parts,
        );
      case LockClockStyle.compact:
        return _CompactClockFace(
          clock: clock,
          showStatus: showStatus,
          caption: caption,
          parts: parts,
          leftAligned: leftAligned,
        );
      case LockClockStyle.mono:
        return _MonoClockFace(
          clock: clock,
          showStatus: showStatus,
          caption: caption,
          parts: parts,
          leftAligned: leftAligned,
        );
      case LockClockStyle.classic:
        break;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final timeSize = this.timeSize ?? classicTimeSize(constraints.biggest);
        final detailScale = (timeSize / 58).clamp(0.9, 1.28).toDouble();
        Widget part(HomeClockPart kind, Widget child) => parts.contains(kind)
            ? child
            : Visibility(
                visible: false,
                maintainState: true,
                maintainAnimation: true,
                maintainSize: true,
                child: child,
              );
        final dateGap = _scaled(7, detailScale, 5, 9);
        Text line(String text, double fontSize) => Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: dateColor,
            fontSize: fontSize,
            height: 1,
            fontWeight: FontWeight.w500,
            letterSpacing: 0,
          ),
        );
        final dateStyle = this.dateStyle;
        final dateLine = dateStyle == null
            ? line(
                localizedLongDate(context, clock.now),
                _scaled(15, detailScale, 13, 19),
              )
            : Text(
                localizedLongDate(context, clock.now),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                textAlign: TextAlign.center,
                style: dateStyle.copyWith(color: dateColor, letterSpacing: 0),
              );
        final caption = this.caption;
        final date = part(
          HomeClockPart.date,
          caption == null
              ? dateLine
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    line(caption, _scaled(13, detailScale, 11, 16)),
                    SizedBox(height: dateGap),
                    dateLine,
                  ],
                ),
        );
        final status = showStatus
            ? part(
                HomeClockPart.status,
                _HomeClockStatus(
                  power: clock.power,
                  thermalReadings: clock.thermalReadings,
                  scale: detailScale,
                ),
              )
            : null;
        final horizontalPadding = math.max(2.0, constraints.maxWidth * 0.035);
        return SizedBox.expand(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: math.max(0, constraints.maxHeight * 0.035),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _GrowUp(
                      factor: timeStretch,
                      gap: this.dateGap ?? dateGap,
                      // A set gap ends at the digits, not the line's top.
                      digits: this.dateGap == null
                          ? null
                          : timeDigitShare *
                                MediaQuery.textScalerOf(context)
                                    .scale(timeSize * timeStretch),
                      // The details take the column's width: the time's
                      // FittedBox lays its child out unbounded.
                      lead: detailsAbove
                          ? SizedBox(
                              width:
                                  constraints.maxWidth - horizontalPadding * 2,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (status != null) ...[
                                    status,
                                    SizedBox(height: dateGap),
                                  ],
                                  date,
                                ],
                              ),
                            )
                          : null,
                      time: part(
                        HomeClockPart.time,
                        Text(
                          localizedTime(context, clock.now),
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          textAlign: TextAlign.center,
                          style: _timeStyle(timeSize, timeStretch),
                        ),
                      ),
                    ),
                  ),
                  if (!detailsAbove) ...[
                    SizedBox(height: dateGap),
                    date,
                    ?status,
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HomeClockStatus extends StatelessWidget {
  const _HomeClockStatus({
    required this.power,
    required this.thermalReadings,
    required this.scale,
    this.alignment = Alignment.center,
    this.boundedWidth = true,
  });

  final HomePowerStatus power;
  final List<HomeThermalReading> thermalReadings;
  final double scale;
  final AlignmentGeometry alignment;
  final bool boundedWidth;

  @override
  Widget build(BuildContext context) {
    final displayLine = localizedBatteryLine(
      context.l10n,
      power.state,
      power.capacity,
    );
    if (displayLine.isEmpty && thermalReadings.isEmpty) {
      return const SizedBox.shrink();
    }

    final accentColor = _batteryAccentColor(power);
    final leftAligned = alignment == Alignment.centerLeft;
    final statusRow = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _HomeClockBatteryGlyph(power: power, color: accentColor, scale: scale),
        if (power.chargeProtocol != null) ...[
          SizedBox(width: _scaled(8, scale, 6, 16)),
          _HomeClockProtocolLabel(
            power: power,
            color: accentColor,
            scale: scale,
          ),
        ],
        SizedBox(width: _scaled(8, scale, 6, 16)),
        Text(
          displayLine,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: accentColor.withValues(alpha: 0.95),
            fontSize: _scaled(14, scale, 12, 28),
            height: 1,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(top: _scaled(8, scale, 5, 16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: leftAligned
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          if (displayLine.isNotEmpty)
            boundedWidth
                ? SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: alignment,
                      child: statusRow,
                    ),
                  )
                : statusRow,
          if (thermalReadings.isNotEmpty) ...[
            SizedBox(height: _scaled(6, scale, 4, 12)),
            Wrap(
              alignment: leftAligned
                  ? WrapAlignment.start
                  : WrapAlignment.center,
              spacing: _scaled(7, scale, 5, 14),
              runSpacing: 3,
              children: [
                for (final reading in thermalReadings)
                  _HomeClockThermalText(reading: reading, scale: scale),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HomeClockBatteryGlyph extends StatelessWidget {
  const _HomeClockBatteryGlyph({
    required this.power,
    required this.color,
    required this.scale,
  });

  final HomePowerStatus power;
  final Color color;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _scaled(42, scale, 36, 76),
      height: _scaled(20, scale, 17, 36),
      child: CustomPaint(
        painter: _HomeClockBatteryPainter(
          level: power.batteryLevel,
          color: color,
          cornerRadiusScale: context.shellTheme.cornerRadiusScale,
        ),
      ),
    );
  }
}

class _HomeClockBatteryPainter extends CustomPainter {
  const _HomeClockBatteryPainter({
    required this.level,
    required this.color,
    required this.cornerRadiusScale,
  });

  final double level;
  final Color color;
  final double cornerRadiusScale;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color.withValues(alpha: 0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final fill = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;

    final terminalWidth = size.width * 0.095;
    final gap = size.width * 0.048;
    final bodyWidth = size.width - terminalWidth - gap;
    final bodyTop = size.height * 0.1;
    final bodyHeight = size.height * 0.8;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, bodyTop, bodyWidth, bodyHeight),
      Radius.circular(size.height * 0.2 * cornerRadiusScale),
    );
    canvas.drawRRect(body, stroke);

    final inset = size.height * 0.15;
    final fillWidth = ((bodyWidth - inset * 2) * level)
        .clamp(0.0, bodyWidth - inset * 2)
        .toDouble();
    if (fillWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inset,
            bodyTop + inset,
            fillWidth,
            bodyHeight - inset * 2,
          ),
          Radius.circular(size.height * 0.1 * cornerRadiusScale),
        ),
        fill,
      );
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          bodyWidth + gap,
          size.height * 0.325,
          terminalWidth,
          size.height * 0.35,
        ),
        Radius.circular(size.height * 0.05 * cornerRadiusScale),
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(covariant _HomeClockBatteryPainter oldDelegate) {
    return oldDelegate.level != level ||
        oldDelegate.color != color ||
        oldDelegate.cornerRadiusScale != cornerRadiusScale;
  }
}

class _HomeClockProtocolLabel extends StatelessWidget {
  const _HomeClockProtocolLabel({
    required this.power,
    required this.color,
    required this.scale,
  });

  final HomePowerStatus power;
  final Color color;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final protocol = power.chargeProtocol;
    if (protocol == null) {
      return const SizedBox.shrink();
    }
    final watts = power.chargeProtocolWatts;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          localizedChargeProtocol(context.l10n, protocol),
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: color,
            fontSize: _scaled(11, scale, 10, 13),
            height: 1,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (watts != null) ...[
          const SizedBox(width: 4),
          Text(
            context.l10n.powerWatts(watts),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: ShellMediaColors.lightForeground.withValues(alpha: 0.90),
              fontSize: _scaled(10, scale, 9, 12),
              height: 1,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}

class _HomeClockThermalText extends StatelessWidget {
  const _HomeClockThermalText({required this.reading, required this.scale});

  final HomeThermalReading reading;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final color = _temperatureColor(reading.deciC);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          localizedThermalSensor(context.l10n, reading.sensor),
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: ShellMediaColors.lightForegroundSecondary.withValues(
              alpha: 0.78,
            ),
            fontSize: _scaled(9, scale, 8, 10),
            height: 1,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 4),
        Text(
          context.l10n.temperatureCelsius((reading.deciC / 10).round()),
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: color,
            fontSize: _scaled(11, scale, 10, 13),
            height: 1,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// A stretched time is set [stretch] times larger in the bundled variable
/// family, narrowed and lightened on its width and weight axes so it keeps the
/// width and stroke the plain size has in that family. The exponents are
/// fitted to Roboto Flex's outlines at display sizes.
TextStyle _timeStyle(double size, double stretch) {
  const style = TextStyle(
    color: ShellMediaColors.lightForeground,
    height: 0.95,
    fontWeight: FontWeight.w300,
    letterSpacing: 0,
  );
  if (stretch == 1.0) {
    return style.copyWith(fontSize: size);
  }
  final fontSize = size * stretch;
  return style.copyWith(
    fontFamily: ShellText.variableFontFamily,
    fontSize: fontSize,
    fontVariations: [
      FontVariation.weight(
        (300 * math.pow(stretch, -0.55)).clamp(100.0, 1000.0).toDouble(),
      ),
      FontVariation.width(
        (100 * math.pow(stretch, -1.09)).clamp(25.0, 151.0).toDouble(),
      ),
      FontVariation.opticalSize(fontSize.clamp(8.0, 144.0).toDouble()),
    ],
  );
}

double _scaled(double value, double scale, double min, double max) {
  return (value * scale).clamp(min, max).toDouble();
}

Color _batteryAccentColor(HomePowerStatus power) {
  if (power.voocCharging) {
    return ShellTelemetryColors.chargingVooc;
  }
  if (power.ppsCharging) {
    return ShellTelemetryColors.chargingPps;
  }
  if (power.pdCharging) {
    return ShellTelemetryColors.chargingPd;
  }
  if (power.fastCharge || power.state == 'charging') {
    return ShellTelemetryColors.charging;
  }
  if (power.state == 'discharging') {
    final capacity = power.capacity;
    if (capacity == null || capacity >= 20) {
      return ShellMediaColors.lightForeground;
    }
    if (capacity >= 15) {
      return ShellTelemetryColors.warning;
    }
    return ShellTelemetryColors.danger;
  }
  return ShellMediaColors.lightForegroundSecondary;
}

Color _temperatureColor(int deciC) {
  if (deciC >= 800) {
    return ShellTelemetryColors.danger;
  }
  if (deciC >= 700) {
    return ShellTelemetryColors.warm;
  }
  if (deciC >= 550) {
    return ShellTelemetryColors.warning;
  }
  return ShellTelemetryColors.nominal;
}
