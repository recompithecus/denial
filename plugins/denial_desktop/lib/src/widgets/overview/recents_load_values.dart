import 'recents_system_stats.dart';

/// One number in the load strip: its name, its value and whether it is past
/// its bad point.
typedef RecentsLoadValue = ({String name, String value, bool bad});

/// What the load strip says, from one sample. The rules are the ones Simon
/// chose for the strip (recents mock-up, 21 Dec 2026): one value each; the
/// GPU's busy share, or its clock only when the share cannot be read; the
/// hotter of the CPU and the GPU; bad past the same points as Denial's
/// panel (90 % load, 92 % memory, 80 °C), with no warning step before them.
List<RecentsLoadValue> recentsLoadValues(RecentsSystemStats stats) {
  final ram = switch ((stats.ramUsedBytes, stats.ramTotalBytes)) {
    (final used?, final total?) when total > 0 => used / total,
    _ => null,
  };
  final hottest = recentsHottest(stats);
  return [
    (
      name: 'CPU',
      value: _percent(stats.cpuTotalUsage),
      bad: (stats.cpuTotalUsage ?? 0) >= recentsLoadBad,
    ),
    (
      name: 'GPU',
      value: recentsShowsGpuClock(stats)
          ? _clock(stats.gpuFreqHz)
          : _percent(stats.gpuUsage),
      bad: (stats.gpuUsage ?? 0) >= recentsLoadBad,
    ),
    (
      name: 'RAM',
      value: switch (stats.ramUsedBytes) {
        final used? => '${(used / 1e9).toStringAsFixed(1)} GB',
        null => recentsLoadMissing,
      },
      bad: (ram ?? 0) >= recentsMemoryBad,
    ),
    (
      name: 'Temp',
      value: hottest == null ? recentsLoadMissing : '${hottest.round()} °C',
      bad: (hottest ?? 0) >= recentsTemperatureBad,
    ),
  ];
}

/// The hotter of the CPU and the GPU; the battery is not counted.
double? recentsHottest(RecentsSystemStats stats) => [
  stats.cpuTempC,
  stats.gpuTempC,
].whereType<double>().fold<double?>(null, (a, b) => a == null || b > a ? b : a);

/// The GPU shows its clock: its busy share cannot be read, its clock can.
bool recentsShowsGpuClock(RecentsSystemStats stats) =>
    stats.gpuUsage == null && (stats.gpuFreqHz ?? 0) > 0;

/// Denial's bad points (recents_stats_paint.dart): load, memory, heat.
const double recentsLoadBad = 0.90;
const double recentsMemoryBad = 0.92;
const double recentsTemperatureBad = 80;

/// A value the phone has not given yet, or cannot give.
const String recentsLoadMissing = '—';

/// The widest each number can be, one list of candidates per number, so
/// the strip is measured once and keeps its width as the values change.
/// With [gpuClock] the GPU's candidates are its clock's, else its share's.
List<List<String>> recentsLoadWidest({required bool gpuClock}) => [
  const ['CPU 100%'],
  gpuClock ? const ['GPU 999 MHz', 'GPU 9.99 GHz'] : const ['GPU 100%'],
  const ['RAM 99.9 GB'],
  const ['Temp 100 °C'],
];

String _percent(double? share) =>
    share == null ? recentsLoadMissing : '${(share * 100).round()}%';

String _clock(int? hz) {
  if (hz == null || hz <= 0) return recentsLoadMissing;
  final mhz = hz / 1e6;
  return mhz >= 999.5
      ? '${(mhz / 1000).toStringAsFixed(2)} GHz'
      : '${mhz.round()} MHz';
}
