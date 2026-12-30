import 'package:denial_desktop/src/widgets/connectivity/mobile_data_usage.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart'
    show QuickTileMeter, QuickTileMeterBar;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:test/test.dart';

const _gb = 1000 * 1000 * 1000;

void main() {
  final l10n = AppLocalizationsEn();
  const dataOn = MobileNetworkSnapshot(
    modemPath: '/org/dmail',
    enabled: true,
    connected: true,
    registered: true,
    operatorName: 'T-Mobile',
  );
  const dataOff = MobileNetworkSnapshot(modemPath: '/org/dmail');

  DataUsageSnapshot usage({
    int total = 3200000000,
    int limit = 10 * _gb,
    DataUsageState state = DataUsageState.ok,
    int dayUsed = 45000000,
    bool hasDay = true,
  }) => DataUsageSnapshot(
    available: true,
    total: total,
    limitBytes: limit,
    warningBytes: 8 * _gb,
    state: state,
    cycleEnd: DateTime(2027, 1, 1),
    dayUsed: dayUsed,
    dayAllowance: hasDay ? 755000000 : 0,
    hasDayAllowance: hasDay,
  );

  MobileDataUsageLine? line(
    DataUsageSnapshot usage, {
    MobileNetworkSnapshot network = dataOn,
    MobileDataTileShows shows = MobileDataTileShows.cycle,
  }) => mobileDataUsageLine(
    network: network,
    usage: usage,
    l10n: l10n,
    locale: 'en',
    shows: shows,
  );

  test('without divergence the tile keeps its usual line', () {
    expect(line(const DataUsageSnapshot()), isNull);
  });

  test('a locked SIM or an off radio keeps its own line', () {
    const locked = MobileNetworkSnapshot(
      modemPath: '/org/dmail',
      unlockRequired: 2,
    );
    expect(line(usage(), network: locked), isNull);
    const radioOff = MobileNetworkSnapshot(
      modemPath: '/org/dmail',
      radioPowered: false,
    );
    expect(line(usage(), network: radioOff), isNull);
  });

  test('normal: what is left and a bar of what is used', () {
    expect(
      line(usage()),
      const MobileDataUsageLine(
        '6.8 GB left',
        meter: QuickTileMeter(fraction: 0.32),
      ),
    );
  });

  test('warning: still what is left, the bar not red', () {
    final shown = line(usage(total: 8 * _gb, state: DataUsageState.warning))!;
    expect(shown.subtitle, '2 GB left');
    expect(shown.meter, const QuickTileMeter(fraction: 0.8));
  });

  test('cut: "Off at 10 GB" and a red bar while data is off', () {
    expect(
      line(
        usage(total: 10 * _gb, state: DataUsageState.cut),
        network: dataOff,
      ),
      const MobileDataUsageLine(
        'Off at 10 GB',
        short: 'Off at limit',
        meter: QuickTileMeter(fraction: 1, atLimit: true),
        cutOff: true,
      ),
    );
  });

  test('"Off" only when the link went down: cut but up reads still on', () {
    final shown = line(usage(total: 10 * _gb, state: DataUsageState.cut))!;
    expect(shown.subtitle, 'Still on, over limit');
    expect(shown.cutOff, isFalse);
  });

  test('reached, then the link goes down before divergence counts again', () {
    final shown = line(
      usage(total: 10 * _gb, state: DataUsageState.reached),
      network: dataOff,
    )!;
    expect(shown.subtitle, 'Off at 10 GB');
    expect(shown.cutOff, isTrue);
  });

  test('switched off but the session still up is not off yet', () {
    const goingDown = MobileNetworkSnapshot(
      modemPath: '/org/dmail',
      connected: true,
    );
    final shown = line(
      usage(total: 10 * _gb, state: DataUsageState.cut),
      network: goingDown,
    )!;
    expect(shown.subtitle, 'Still on, over limit');
  });

  test('reached: the limit could not turn data off', () {
    expect(
      line(usage(total: 10 * _gb, state: DataUsageState.reached)),
      const MobileDataUsageLine(
        'Still on, over limit',
        short: 'Still on',
        meter: QuickTileMeter(fraction: 1, atLimit: true),
      ),
    );
  });

  test('overridden: no limit until the cycle starts over', () {
    expect(
      line(usage(total: 10200000000, state: DataUsageState.overridden)),
      const MobileDataUsageLine(
        'No limit to Jan 1',
        short: 'No limit',
        meter: QuickTileMeter(fraction: 1),
      ),
    );
  });

  test('turned off by hand before the limit: Off, with the bar', () {
    expect(
      line(usage(), network: dataOff),
      const MobileDataUsageLine('Off', meter: QuickTileMeter(fraction: 0.32)),
    );
  });

  test('no limit: what is used, no bar', () {
    expect(line(usage(limit: 0)), const MobileDataUsageLine('3.2 GB used'));
  });

  group('set to today', () {
    const today = MobileDataTileShows.today;

    test('what is left of the day, and its bar', () {
      expect(
        line(usage(), shows: today),
        const MobileDataUsageLine(
          '710 MB left today',
          short: 'Day 710 MB',
          meter: QuickTileMeter(fraction: 45 / 755),
        ),
      );
    });

    test('past the day: how far, a full bar, not red', () {
      expect(
        line(usage(dayUsed: 900000000), shows: today),
        const MobileDataUsageLine(
          '145 MB over today',
          short: 'Over today',
          meter: QuickTileMeter(fraction: 1),
        ),
      );
    });

    test('without an allowance it shows the cycle', () {
      final none = usage(hasDay: false);
      expect(line(none, shows: today), line(none));
      expect(line(none, shows: today)!.subtitle, '6.8 GB left');
    });

    test('off, still on and lifted look the same in both', () {
      for (final (state, network) in [
        (DataUsageState.cut, dataOff),
        (DataUsageState.reached, dataOn),
        (DataUsageState.overridden, dataOn),
      ]) {
        final at = usage(total: 10 * _gb, state: state);
        expect(
          line(at, network: network, shows: today),
          line(at, network: network),
        );
      }
    });
  });

  test('the limit red follows the ink, not the appearance', () {
    expect(
      QuickTileMeterBar.limitColor(const Color(0xff000000)),
      ShellColorScheme.light.performanceBad,
    );
    expect(
      QuickTileMeterBar.limitColor(ShellColorScheme.light.textTertiary),
      ShellColorScheme.light.performanceBad,
    );
    expect(
      QuickTileMeterBar.limitColor(ShellColorScheme.dark.textTertiary),
      ShellColorScheme.dark.performanceBad,
    );
  });
}
