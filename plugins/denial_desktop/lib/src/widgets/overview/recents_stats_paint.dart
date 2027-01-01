part of 'recents_stats_panel.dart';

class _HorizontalBarPainter extends CustomPainter {
  const _HorizontalBarPainter({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final radius = Radius.circular(size.height * 0.5);
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = track,
    );
    final clamped = fraction.clamp(0.0, 1.0);
    if (clamped <= 0.005) return;
    final fillWidth = math.max(size.height, size.width * clamped);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, fillWidth, size.height),
        radius,
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _HorizontalBarPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.color != color ||
        oldDelegate.track != track;
  }
}

/// Minimal vertical per-core CPU bars floating on subtle translucent tracks.
class _CpuCoreBarsPainter extends CustomPainter {
  const _CpuCoreBarsPainter({
    required this.cores,
    required this.coreSlots,
    required this.accent,
    required this.warning,
    required this.hot,
    required this.track,
  });

  final List<double> cores;
  final int coreSlots;
  final Color accent;
  final Color warning;
  final Color hot;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || coreSlots <= 0) return;

    final gap = coreSlots <= 8 ? 5.0 : (coreSlots <= 16 ? 3.0 : 2.0);
    final totalGap = gap * (coreSlots - 1);
    final barWidth = ((size.width - totalGap) / coreSlots).clamp(2.2, 16.0);
    final usedWidth = barWidth * coreSlots + totalGap;
    final startX = (size.width - usedWidth) * 0.5;
    final radius = Radius.circular(math.min(barWidth * 0.5, 2.5));

    final trackPaint = Paint()..color = track;
    for (var i = 0; i < coreSlots; i++) {
      final x = startX + i * (barWidth + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 0, barWidth, size.height),
          radius,
        ),
        trackPaint,
      );

      if (i >= cores.length) continue;
      final value = cores[i].clamp(0.0, 1.0);
      final minBar = value > 0.01 ? 2.5 : 1.5;
      final fillHeight = math.max(minBar, size.height * value);
      final fillRect = Rect.fromLTWH(
        x,
        size.height - fillHeight,
        barWidth,
        fillHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(fillRect, radius),
        Paint()..color = _barColor(value),
      );
    }
  }

  Color _barColor(double load) {
    if (load >= 0.88) {
      return Color.lerp(warning, hot, ((load - 0.88) / 0.12).clamp(0.0, 1.0))!;
    }
    if (load >= 0.68) {
      return Color.lerp(
        accent,
        warning,
        ((load - 0.68) / 0.20).clamp(0.0, 1.0),
      )!;
    }
    return accent;
  }

  @override
  bool shouldRepaint(covariant _CpuCoreBarsPainter oldDelegate) {
    return oldDelegate.coreSlots != coreSlots ||
        oldDelegate.accent != accent ||
        oldDelegate.warning != warning ||
        oldDelegate.hot != hot ||
        oldDelegate.track != track ||
        !_doubleListEquals(oldDelegate.cores, cores);
  }
}

List<double> _lerpCoreLists(List<double> from, List<double> to, double t) {
  if (to.isEmpty) return const <double>[];
  if (t >= 1.0 || from.length != to.length) return to;
  return List<double>.generate(
    to.length,
    (index) => lerpDouble(from[index], to[index], t)!,
    growable: false,
  );
}

bool _doubleListEquals(List<double> a, List<double> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Color _fade(Color color, double opacity) =>
    opacity >= 1.0 ? color : color.withValues(alpha: color.a * opacity);

Color _trackColor(ShellColorScheme colors) =>
    colors.brightness == Brightness.dark
    ? const Color(0x2AFFFFFF)
    : const Color(0x26000000);

List<Shadow> _subtleTextShadows(
  ShellColorScheme colors, {
  double opacity = 1.0,
}) => <Shadow>[
  Shadow(
    color: _fade(
      colors.brightness == Brightness.dark
          ? const Color(0x55000000)
          : const Color(0x24000000),
      opacity,
    ),
    blurRadius: 4,
  ),
];

TextStyle _metricStyle(
  BuildContext context, {
  Color? color,
  double fontSize = 10.5,
  double opacity = 1.0,
}) {
  final colors = context.shellColors;
  return TextStyle(
    color: _fade(color ?? colors.textPrimary, opacity),
    fontSize: fontSize,
    fontWeight: context.textWeight(FontWeight.w600),
    height: 1,
    decoration: TextDecoration.none,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    shadows: _subtleTextShadows(colors, opacity: opacity),
  );
}

TextStyle _subMetricStyle(ShellColorScheme colors, {double opacity = 1.0}) {
  return TextStyle(
    color: _fade(colors.textSecondary, opacity),
    fontSize: 9.5,
    fontWeight: FontWeight.w500,
    height: 1,
    decoration: TextDecoration.none,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    shadows: _subtleTextShadows(colors, opacity: opacity),
  );
}

Color _loadTextColor(ShellColorScheme colors, double load) {
  if (load >= 0.90) return colors.performanceBad;
  if (load >= 0.72) return colors.performanceWarning;
  return colors.textPrimary;
}

Color _loadBarColor(Color accent, ShellColorScheme colors, double load) {
  if (load >= 0.90) return colors.performanceBad;
  if (load >= 0.72) return colors.performanceWarning;
  return accent;
}

Color _ramTextColor(ShellColorScheme colors, double fraction) {
  if (fraction >= 0.92) return colors.performanceBad;
  if (fraction >= 0.80) return colors.performanceWarning;
  return colors.textPrimary;
}

Color _tempTextColor(ShellColorScheme colors, double tempC) {
  if (tempC >= 80.0) return colors.performanceBad;
  if (tempC >= 65.0) return colors.performanceWarning;
  return colors.textPrimary;
}

Color _memoryColor(Color accent, ShellColorScheme colors, double fraction) {
  if (fraction >= 0.92) return colors.performanceBad;
  if (fraction >= 0.80) return colors.performanceWarning;
  return accent;
}

Color _thermalColor(Color base, ShellColorScheme colors, double tempC) {
  if (tempC >= 80.0) return colors.performanceBad;
  if (tempC >= 65.0) return colors.performanceWarning;
  return base;
}

String? _formatFreq(int? freqHz, {required bool compact}) {
  if (freqHz == null || freqHz <= 0) return null;
  final mhz = freqHz / 1000000.0;
  if (mhz >= 1000.0) {
    final ghz = mhz / 1000.0;
    return compact
        ? '${ghz.toStringAsFixed(2)}G'
        : '${ghz.toStringAsFixed(2)} GHz';
  }
  return compact ? '${mhz.round()}M' : '${mhz.round()} MHz';
}

String? _formatRam(int? usedBytes, int? totalBytes, {required bool compact}) {
  if (usedBytes == null || totalBytes == null || totalBytes <= 0) {
    return null;
  }
  const gib = 1024.0 * 1024.0 * 1024.0;
  final usedGb = usedBytes / gib;
  final totalGb = totalBytes / gib;
  if (compact) {
    return '${usedGb.toStringAsFixed(1)}/${totalGb.toStringAsFixed(0)}G';
  }
  return '${usedGb.toStringAsFixed(1)}/${totalGb.toStringAsFixed(1)} GB';
}
