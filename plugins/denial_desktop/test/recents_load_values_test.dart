import 'package:denial_desktop/src/widgets/overview/recents_load_values.dart';
import 'package:denial_desktop/src/widgets/overview/recents_system_stats.dart';
import 'package:flutter_test/flutter_test.dart';

String _line(RecentsSystemStats s) =>
    recentsLoadValues(s).map((v) => '${v.name} ${v.value}').join(' | ');

List<String> _bad(RecentsSystemStats s) => [
  for (final v in recentsLoadValues(s))
    if (v.bad) v.name,
];

void main() {
  group('the load strip', () {
    test('one value each: GPU busy, the hotter of CPU and GPU', () {
      const s = RecentsSystemStats(
        cpuTotalUsage: 0.187,
        gpuUsage: 0.269,
        gpuFreqHz: 282000000,
        ramUsedBytes: 6266105856,
        ramTotalBytes: 23928942592,
        cpuTempC: 43.6,
        gpuTempC: 48.6,
        batteryTempC: 52,
      );
      // The battery is hotter but not shown; the GPU's clock is not shown.
      expect(_line(s), 'CPU 19% | GPU 27% | RAM 6.3 GB | Temp 49 °C');
      expect(recentsShowsGpuClock(s), isFalse);
    });

    test('the GPU clock only when its busy share cannot be read', () {
      const mhz = RecentsSystemStats(gpuFreqHz: 282000000);
      expect(_line(mhz), contains('GPU 282 MHz'));
      expect(recentsShowsGpuClock(mhz), isTrue);
      expect(
        _line(const RecentsSystemStats(gpuFreqHz: 1200000000)),
        contains('GPU 1.20 GHz'),
      );
      // 999.6 MHz would round to "1000 MHz": it is written in GHz.
      expect(
        _line(const RecentsSystemStats(gpuFreqHz: 999600000)),
        contains('GPU 1.00 GHz'),
      );
      // Neither can be read.
      expect(_line(const RecentsSystemStats()), contains('GPU —'));
      expect(recentsShowsGpuClock(const RecentsSystemStats()), isFalse);
    });

    test('nothing read yet', () {
      expect(_line(RecentsSystemStats.empty), 'CPU — | GPU — | RAM — | Temp —');
      expect(_bad(RecentsSystemStats.empty), isEmpty);
    });

    test('bad only past the bad points; no warning step before them', () {
      const below = RecentsSystemStats(
        cpuTotalUsage: 0.89,
        gpuUsage: 0.72,
        ramUsedBytes: 91,
        ramTotalBytes: 100,
        cpuTempC: 79.4,
      );
      expect(_bad(below), isEmpty);
      const past = RecentsSystemStats(
        cpuTotalUsage: 0.90,
        gpuUsage: 0.95,
        ramUsedBytes: 92,
        ramTotalBytes: 100,
        gpuTempC: 80,
      );
      expect(_bad(past), ['CPU', 'GPU', 'RAM', 'Temp']);
    });

    test('a GPU shown by its clock is never bad', () {
      const s = RecentsSystemStats(gpuFreqHz: 1200000000);
      expect(_bad(s), isEmpty);
    });

    test('the widest candidates follow what the GPU shows', () {
      expect(recentsLoadWidest(gpuClock: false)[1], ['GPU 100%']);
      expect(recentsLoadWidest(gpuClock: true)[1], contains('GPU 999 MHz'));
      expect(recentsLoadWidest(gpuClock: true), hasLength(4));
    });
  });
}
