part of 'recents_stats_panel.dart';

class _MinimalStatsGrid extends StatelessWidget {
  const _MinimalStatsGrid({
    required this.previous,
    required this.current,
    required this.blend,
    required this.opacity,
  });

  final RecentsSystemStats previous;
  final RecentsSystemStats current;
  final double blend;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: _CpuStat(
                previous: previous,
                current: current,
                blend: blend,
                opacity: opacity,
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: _GpuStat(
                previous: previous,
                current: current,
                blend: blend,
                opacity: opacity,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: _RamStat(
                previous: previous,
                current: current,
                blend: blend,
                opacity: opacity,
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: _TempStat(
                previous: previous,
                current: current,
                blend: blend,
                opacity: opacity,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CompactStatsRow extends StatelessWidget {
  const _CompactStatsRow({
    required this.previous,
    required this.current,
    required this.blend,
    required this.opacity,
  });

  final RecentsSystemStats previous;
  final RecentsSystemStats current;
  final double blend;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          child: _CpuStat(
            previous: previous,
            current: current,
            blend: blend,
            opacity: opacity,
            compact: true,
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: _GpuStat(
            previous: previous,
            current: current,
            blend: blend,
            opacity: opacity,
            compact: true,
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: _RamStat(
            previous: previous,
            current: current,
            blend: blend,
            opacity: opacity,
            compact: true,
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: _TempStat(
            previous: previous,
            current: current,
            blend: blend,
            opacity: opacity,
            compact: true,
          ),
        ),
      ],
    );
  }
}

class _CpuStat extends StatelessWidget {
  const _CpuStat({
    required this.previous,
    required this.current,
    required this.blend,
    required this.opacity,
    this.compact = false,
  });

  final RecentsSystemStats previous;
  final RecentsSystemStats current;
  final double blend;
  final double opacity;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final usage = current.cpuTotalUsage;
    final reading = usage == null ? '--' : '${(usage * 100).round()}%';
    final cores = _lerpCoreLists(
      previous.cpuPerCoreUsage,
      current.cpuPerCoreUsage,
      blend,
    );
    final slots = current.cpuCoreCount > 0
        ? current.cpuCoreCount
        : (cores.isNotEmpty ? cores.length : 8);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _StatHeader(
          label: 'CPU',
          opacity: opacity,
          trailing: Text(
            reading,
            maxLines: 1,
            style: _metricStyle(
              colors,
              opacity: opacity,
              color: usage != null
                  ? _loadTextColor(colors, usage)
                  : colors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: compact ? 13 : 16,
          child: CustomPaint(
            painter: _CpuCoreBarsPainter(
              cores: cores,
              coreSlots: slots,
              accent: _fade(theme.accent, opacity),
              warning: _fade(colors.performanceWarning, opacity),
              hot: _fade(colors.performanceBad, opacity),
              track: _fade(_trackColor(colors), opacity),
            ),
          ),
        ),
      ],
    );
  }
}

class _GpuStat extends StatelessWidget {
  const _GpuStat({
    required this.previous,
    required this.current,
    required this.blend,
    required this.opacity,
    this.compact = false,
  });

  final RecentsSystemStats previous;
  final RecentsSystemStats current;
  final double blend;
  final double opacity;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final usage = current.gpuUsage;
    final freqText = _formatFreq(current.gpuFreqHz, compact: compact);
    final usageText = usage == null ? null : '${(usage * 100).round()}%';

    final animatedUsage = usage == null
        ? null
        : lerpDouble(previous.gpuUsage ?? usage, usage, blend);
    final freqFrac = current.gpuFreqFraction;
    final animatedFreq = freqFrac == null
        ? null
        : lerpDouble(previous.gpuFreqFraction ?? freqFrac, freqFrac, blend);

    final freqColor = Color.lerp(theme.accent, colors.performanceGood, 0.55)!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _StatHeader(
          label: 'GPU',
          opacity: opacity,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (freqText != null)
                Text(
                  freqText,
                  maxLines: 1,
                  style: _subMetricStyle(colors, opacity: opacity),
                ),
              if (freqText != null && usageText != null)
                const SizedBox(width: 6),
              Text(
                usageText ?? (freqText == null ? '--' : ''),
                maxLines: 1,
                style: _metricStyle(
                  colors,
                  opacity: opacity,
                  color: usage != null
                      ? _loadTextColor(colors, usage)
                      : colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: compact ? 13 : 16,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _GrowingLine(
                  fraction: animatedUsage ?? animatedFreq ?? 0.0,
                  color: _fade(
                    animatedUsage != null
                        ? _loadBarColor(
                            theme.accent,
                            colors,
                            animatedUsage.clamp(0.0, 1.0),
                          )
                        : freqColor,
                    opacity,
                  ),
                  track: _fade(_trackColor(colors), opacity),
                  height: 3.5,
                ),
                if (animatedUsage != null && animatedFreq != null) ...<Widget>[
                  const SizedBox(height: 4),
                  _GrowingLine(
                    fraction: animatedFreq,
                    color: _fade(freqColor.withValues(alpha: 0.85), opacity),
                    track: _fade(_trackColor(colors), opacity),
                    height: 2.2,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RamStat extends StatelessWidget {
  const _RamStat({
    required this.previous,
    required this.current,
    required this.blend,
    required this.opacity,
    this.compact = false,
  });

  final RecentsSystemStats previous;
  final RecentsSystemStats current;
  final double blend;
  final double opacity;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final fraction = current.ramFraction;
    final animatedFraction = fraction == null
        ? 0.0
        : lerpDouble(previous.ramFraction ?? fraction, fraction, blend)!;
    final amountText = _formatRam(
      current.ramUsedBytes,
      current.ramTotalBytes,
      compact: compact,
    );
    final pctText = fraction == null ? null : '${(fraction * 100).round()}%';
    final barColor = fraction == null
        ? theme.accent
        : _memoryColor(theme.accent, colors, fraction);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _StatHeader(
          label: 'RAM',
          opacity: opacity,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (amountText != null)
                Text(
                  amountText,
                  maxLines: 1,
                  style: _subMetricStyle(colors, opacity: opacity),
                ),
              if (!compact && amountText != null && pctText != null)
                const SizedBox(width: 6),
              if (!compact || amountText == null)
                Text(
                  pctText ?? '--',
                  maxLines: 1,
                  style: _metricStyle(
                    colors,
                    opacity: opacity,
                    color: fraction != null
                        ? _ramTextColor(colors, fraction)
                        : colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        _GrowingLine(
          fraction: animatedFraction,
          color: _fade(barColor, opacity),
          track: _fade(_trackColor(colors), opacity),
          height: 3.5,
        ),
      ],
    );
  }
}

class _TempStat extends StatelessWidget {
  const _TempStat({
    required this.previous,
    required this.current,
    required this.blend,
    required this.opacity,
    this.compact = false,
  });

  static const double _minC = 20.0;
  static const double _maxC = 95.0;

  final RecentsSystemStats previous;
  final RecentsSystemStats current;
  final double blend;
  final double opacity;
  final bool compact;

  static double _norm(double tempC) =>
      ((tempC - _minC) / (_maxC - _minC)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final gpuBaseColor = Color.lerp(
      theme.accent,
      colors.performanceGood,
      0.55,
    )!;

    final sensors = <_ThermalBarData>[
      if (current.cpuTempC case final temp?)
        _ThermalBarData(
          tag: 'C',
          tempC: temp,
          fraction: lerpDouble(
            _norm(previous.cpuTempC ?? temp),
            _norm(temp),
            blend,
          )!,
          color: _thermalColor(theme.accent, colors, temp),
        ),
      if (current.gpuTempC case final temp?)
        _ThermalBarData(
          tag: 'G',
          tempC: temp,
          fraction: lerpDouble(
            _norm(previous.gpuTempC ?? temp),
            _norm(temp),
            blend,
          )!,
          color: _thermalColor(gpuBaseColor, colors, temp),
        ),
      if (!compact && current.batteryTempC != null)
        _ThermalBarData(
          tag: 'B',
          tempC: current.batteryTempC!,
          fraction: lerpDouble(
            _norm(previous.batteryTempC ?? current.batteryTempC!),
            _norm(current.batteryTempC!),
            blend,
          )!,
          color: _thermalColor(
            colors.textSecondary,
            colors,
            current.batteryTempC!,
          ),
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _StatHeader(
          label: 'TEMP',
          opacity: opacity,
          trailing: sensors.isEmpty
              ? Text(
                  '--',
                  maxLines: 1,
                  style: _metricStyle(
                    colors,
                    opacity: opacity,
                    color: colors.textSecondary,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var i = 0; i < sensors.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 6),
                      Text(
                        '${sensors[i].tag} ${sensors[i].tempC.round()}°',
                        maxLines: 1,
                        style: _metricStyle(
                          colors,
                          opacity: opacity,
                          fontSize: 10.0,
                          color: _tempTextColor(colors, sensors[i].tempC),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 6),
        if (sensors.isEmpty)
          _GrowingLine(
            fraction: 0.0,
            color: _fade(theme.accent, opacity),
            track: _fade(_trackColor(colors), opacity),
            height: 3.5,
          )
        else
          Row(
            children: <Widget>[
              for (var i = 0; i < sensors.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _GrowingLine(
                    fraction: sensors[i].fraction,
                    color: _fade(sensors[i].color, opacity),
                    track: _fade(_trackColor(colors), opacity),
                    height: 3.5,
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

final class _ThermalBarData {
  const _ThermalBarData({
    required this.tag,
    required this.tempC,
    required this.fraction,
    required this.color,
  });

  final String tag;
  final double tempC;
  final double fraction;
  final Color color;
}

class _StatHeader extends StatelessWidget {
  const _StatHeader({
    required this.label,
    required this.trailing,
    required this.opacity,
  });

  final String label;
  final Widget trailing;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    return SizedBox(
      height: 13,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: _fade(colors.textSecondary, opacity),
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.7,
              height: 1,
              decoration: TextDecoration.none,
              shadows: _subtleTextShadows(colors, opacity: opacity),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: trailing,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GrowingLine extends StatelessWidget {
  const _GrowingLine({
    required this.fraction,
    required this.color,
    required this.track,
    required this.height,
  });

  final double fraction;
  final Color color;
  final Color track;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _HorizontalBarPainter(
          fraction: fraction,
          color: color,
          track: track,
        ),
      ),
    );
  }
}
