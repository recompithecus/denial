import 'package:denial_flutter_sdk/controls.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import 'package:denial_sdk/system.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

/// The status row's measures at scale 1. Icons are drawn [iconHeight]
/// tall, groups sit [gap] apart, and a label sits [labelGap] from its mark.
abstract final class StatusRowMetrics {
  static const double iconHeight = 14;
  static const double gap = 8;
  static const double labelGap = 4;

  /// Capital and figure height as a fraction of the font size in the
  /// shell's sans (Noto Sans 0.714, Inter 0.728).
  static const double capHeight = 0.72;
}

/// The distance from the top of [style]'s line box to the middle of its
/// capitals. A line box keeps room for descenders, so centring the box
/// lifts the capitals. The paragraph paints its baseline on a whole logical
/// pixel, so this rounds it too.
double capCentreOf(TextStyle style, TextScaler textScaler) {
  final painter = TextPainter(
    text: TextSpan(text: 'H', style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();
  final baseline = painter
      .computeDistanceToActualBaseline(TextBaseline.alphabetic)
      .roundToDouble();
  painter.dispose();
  final fontSize = textScaler.scale(style.fontSize ?? ShellText.base.fontSize!);
  return baseline - StatusRowMetrics.capHeight * fontSize / 2;
}

/// One line of text with its capitals centred in a box [height] tall.
class _CapCentredText extends StatelessWidget {
  const _CapCentredText(this.text, {required this.height, required this.style});

  final String text;
  final double height;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final capCentre = capCentreOf(
      DefaultTextStyle.of(context).style.merge(style),
      MediaQuery.textScalerOf(context),
    );
    return SizedBox(
      height: height,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        widthFactor: 1,
        child: Transform.translate(
          offset: Offset(0, height / 2 - capCentre),
          child: Text(text, maxLines: 1, softWrap: false, style: style),
        ),
      ),
    );
  }
}

/// iOS-style rounded battery capsule with a level fill, charge nub, and an
/// optional centered mark: a bolt while charging, a plug while the device
/// runs from the charger and the battery is held.
class _BatteryCapsule extends StatelessWidget {
  const _BatteryCapsule({
    required this.level,
    required this.fill,
    required this.charging,
    required this.held,
    required this.scale,
    required this.foreground,
  });

  final double level;
  final Color fill;
  final bool charging;
  final bool held;
  final double scale;
  final Color foreground;

  static const double width = 25;
  static const double height = 13;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final outline = foreground.withValues(alpha: 0.48);
    return SizedBox(
      width: width * s,
      height: height * s,
      child: Stack(
        children: [
          Positioned.fill(
            right: 3.4 * s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: outline, width: 1.3 * s),
                borderRadius: context.shellTheme.borderRadius(height * s / 2),
              ),
            ),
          ),
          Positioned(
            right: 0.4 * s,
            top: height * s / 2 - 2.3 * s,
            width: 1.8 * s,
            height: 4.6 * s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: outline,
                borderRadius: context.shellTheme.borderRadius(0.9 * s),
              ),
            ),
          ),
          Positioned(
            left: 2.7 * s,
            top: 2.7 * s,
            bottom: 2.7 * s,
            width: (width - 2.7 - 4.8) * s * level,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: context.shellTheme.borderRadius(3.8 * s),
              ),
            ),
          ),
          if (charging)
            Positioned.fill(
              right: 3.4 * s,
              child: Center(
                child: Icon(
                  Icons.bolt_rounded,
                  size: 11 * s,
                  color: ShellMediaColors.contrastLight,
                ),
              ),
            )
          else if (held)
            Positioned.fill(
              right: 3.4 * s,
              child: Center(
                child: CustomPaint(
                  size: Size(11 * s, 8 * s),
                  painter: const _PlugPainter(ShellMediaColors.contrastLight),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A plug lying along the battery, its prongs toward the nub. Drawn, not an
/// icon: the shell's icon font keeps only the glyphs its build finds.
class _PlugPainter extends CustomPainter {
  const _PlugPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // In a box 11 wide and 8 high.
    final x = size.width / 11;
    final y = size.height / 8;
    final paint = Paint()..color = color;
    RRect part(
      double left,
      double top,
      double right,
      double bottom,
      double r,
    ) => RRect.fromLTRBR(
      left * x,
      top * y,
      right * x,
      bottom * y,
      Radius.circular(r * x),
    );
    canvas
      ..drawRRect(part(0, 3.4, 3.4, 4.6, 0.4), paint)
      ..drawRRect(part(2.6, 1.2, 7.2, 6.8, 1.4), paint)
      ..drawRRect(part(6.6, 2.1, 10.2, 3.3, 0.5), paint)
      ..drawRRect(part(6.6, 4.7, 10.2, 5.9, 0.5), paint);
  }

  @override
  bool shouldRepaint(_PlugPainter old) => old.color != color;
}

Color _batteryFill(BatteryStatus status, Color foreground) {
  if (status.charging) {
    return ShellTelemetryColors.chargingVooc;
  }
  // The plug is drawn light, as the bolt is: it needs a fill of its own.
  if (status.held) {
    return ShellTelemetryColors.held;
  }
  final capacity = status.capacity;
  if (capacity != null && capacity <= 15) {
    return ShellTelemetryColors.danger;
  }
  return foreground;
}

bool _batteryLow(BatteryStatus status) =>
    !status.charging && status.capacity != null && status.capacity! <= 15;

/// Battery percentage label beside a rounded level capsule.
class BatteryMark extends StatelessWidget {
  const BatteryMark({
    super.key,
    required this.status,
    this.scale = 1.0,
    this.textScale,
    this.gap,
    this.color,
  });

  final BatteryStatus status;
  final double scale;
  final double? textScale;

  /// Space between the percentage and the capsule, 4.5 × [scale] if null.
  final double? gap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final level = ((status.capacity ?? 64) / 100.0).clamp(0.0, 1.0);
    final foreground = color ?? context.shellColors.textPrimary;
    final low = _batteryLow(status);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CapCentredText(
          status.capacity == null
              ? context.l10n.batteryCapacityUnavailable
              : context.l10n.percentCompact(status.capacity!),
          height: _BatteryCapsule.height * scale,
          style: TextStyle(
            color: low ? ShellTelemetryColors.danger : foreground,
            fontSize: 12.5 * (textScale ?? scale),
            height: 1,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
            decoration: TextDecoration.none,
          ),
        ),
        SizedBox(width: gap ?? 4.5 * scale),
        _BatteryCapsule(
          level: level,
          fill: _batteryFill(status, foreground),
          charging: status.charging,
          held: status.held,
          scale: scale,
          foreground: foreground,
        ),
      ],
    );
  }
}

class BatteryIconMark extends StatelessWidget {
  const BatteryIconMark({
    super.key,
    required this.status,
    this.scale = 1.0,
    this.color,
  });

  final BatteryStatus status;
  final double scale;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final level = ((status.capacity ?? 64) / 100.0).clamp(0.0, 1.0);
    final foreground = color ?? context.shellColors.textPrimary;

    return _BatteryCapsule(
      level: level,
      fill: _batteryFill(status, foreground),
      charging: status.charging,
      held: status.held,
      scale: scale,
      foreground: foreground,
    );
  }
}

/// Four ascending pill bars.
class SignalGlyph extends StatelessWidget {
  const SignalGlyph({
    super.key,
    required this.active,
    this.strength = 0,
    this.scale = 1.0,
    this.color,
  });

  final bool active;
  final int strength;
  final double scale;
  final Color? color;

  static const double height = 11;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? context.shellColors.textPrimary;
    final bars = active ? (strength.clamp(0, 100) / 25).ceil() : 0;
    return SizedBox(
      width: 20 * scale,
      height: height * scale,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++) ...[
            Container(
              width: 3.2 * scale,
              height: (4.4 + i * 2.2) * scale,
              decoration: BoxDecoration(
                color: i < bars
                    ? foreground
                    : foreground.withValues(alpha: 0.28),
                borderRadius: context.shellTheme.borderRadius(1.6 * scale),
              ),
            ),
            if (i != 3) SizedBox(width: 2.4 * scale),
          ],
        ],
      ),
    );
  }
}

/// The compact status cluster (signal · wifi · battery) shared by the status
/// bar and the shade header.
class StatusCluster extends StatelessWidget {
  const StatusCluster({
    super.key,
    required this.battery,
    this.color,
    this.scale = 1,
  });

  final BatteryStatus battery;
  final Color? color;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MobileConnectivityMarks(color: color, scale: scale),
        SizedBox(width: StatusRowMetrics.gap * scale),
        BatteryMark(
          status: battery,
          scale: _batteryScale * scale,
          textScale: 1.18,
          gap: StatusRowMetrics.labelGap * scale,
          color: color,
        ),
      ],
    );
  }
}

/// Draws the capsule [StatusRowMetrics.iconHeight] tall.
const _batteryScale = StatusRowMetrics.iconHeight / _BatteryCapsule.height;

// The Wi-Fi fan's ink in its Material icon square (wifi_rounded).
const _wifiFanWidth = 0.864;
const _wifiFanHeight = 0.631;

class StatusIconCluster extends StatelessWidget {
  const StatusIconCluster({super.key, required this.battery, this.color});

  final BatteryStatus battery;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MobileConnectivityMarks(color: color),
        const SizedBox(width: StatusRowMetrics.gap),
        BatteryIconMark(status: battery, scale: _batteryScale, color: color),
      ],
    );
  }
}

class MobileConnectivityMarks extends ConsumerWidget {
  const MobileConnectivityMarks({super.key, this.color, this.scale = 1});
  final Color? color;
  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wifi = ref
        .watch(networkConnectivityProvider)
        .snapshot
        .connectedNetwork;
    final discovery = ref.watch(mobileNetworkProvider);
    final lastMobile = discovery.value ?? const MobileNetworkSnapshot();
    final mobile = discovery.isLoading || discovery.hasError
        ? lastMobile.unavailable()
        : lastMobile;
    final airplaneMode =
        ref.watch(airplaneModeProvider.select((state) => state.enabled)) ||
        (mobile.modemPath != null && !mobile.radioPowered);
    final foreground = color ?? context.shellColors.textPrimary;
    // The bars show the network's signal whenever the SIM is registered, with
    // or without mobile data; the technology shows while data runs over it.
    final signal =
        mobile.simPresence == MobileSimPresence.present &&
        mobile.radioPowered &&
        mobile.registered &&
        !mobile.locked;
    final iconHeight = StatusRowMetrics.iconHeight * scale;
    final wifiSize = iconHeight / _wifiFanHeight;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (airplaneMode) ...[
          Semantics(
            label: 'Airplane mode',
            child: Icon(
              Icons.airplanemode_active_rounded,
              size: 18 * scale,
              color: foreground,
            ),
          ),
          SizedBox(width: StatusRowMetrics.gap * scale),
        ] else if (mobile.showCellular) ...[
          Semantics(
            label: mobile.cellularWorking
                ? context.l10n.mobileConnected
                : mobile.simPresence == MobileSimPresence.unknown ||
                      !mobile.managerAvailable
                ? context.l10n.mobileUnavailable
                : context.l10n.mobileDisconnected,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SignalGlyph(
                  active: signal,
                  strength: mobile.strength,
                  scale: iconHeight / SignalGlyph.height,
                  color: color,
                ),
                if (mobile.cellularWorking && mobile.technology.isNotEmpty) ...[
                  SizedBox(width: StatusRowMetrics.labelGap * scale),
                  _CapCentredText(
                    mobile.technology,
                    height: iconHeight,
                    style: ShellText.base.copyWith(
                      color: foreground,
                      fontSize: 11 * scale,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
                  ),
                ],
                if (!signal)
                  Icon(
                    Icons.priority_high_rounded,
                    size: 12 * scale,
                    color: foreground,
                  ),
              ],
            ),
          ),
          SizedBox(width: StatusRowMetrics.gap * scale),
        ],
        // A box the size of the fan, so the gaps meet its ink.
        SizedBox(
          width: wifiSize * _wifiFanWidth,
          height: iconHeight,
          child: OverflowBox(
            minWidth: wifiSize,
            maxWidth: wifiSize,
            minHeight: wifiSize,
            maxHeight: wifiSize,
            child: WifiStatusIcon(
              active: wifi != null,
              strength: wifi?.strength ?? 0,
              size: wifiSize,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
