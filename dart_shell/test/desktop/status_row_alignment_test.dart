import 'dart:async';

import 'package:denial_desktop/src/widgets/shade/status_glyphs.dart';
import 'package:denial_flutter_sdk/controls.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_sdk/system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// No real network services, SIM reads, or device/UI events are used.
class _ConnectedWifi extends NetworkConnectivityController {
  @override
  NetworkConnectivityState build() =>
      NetworkConnectivityState.initial().copyWith(
        snapshot: NetworkSnapshot(
          serviceAvailable: true,
          wifiDeviceAvailable: true,
          wirelessHardwareEnabled: true,
          wirelessEnabled: true,
          status: NetworkConnectivityStatus.online,
          networks: [
            WifiNetwork(
              ssid: 'test',
              ssidBytes: [116, 101, 115, 116],
              security: WifiSecurity.open,
              strength: 80,
              frequency: 2400,
              devicePath: '/wifi/0',
              networkPath: '/ap/0',
              savedNetworkPath: null,
              connected: true,
              available: true,
            ),
          ],
          activeNetworkPath: '/ap/0',
          devicePath: '/wifi/0',
          lastScan: 0,
          radioPermission: NetworkPermission.allowed,
          controlPermission: NetworkPermission.allowed,
          modifyPermission: NetworkPermission.allowed,
        ),
      );
}

const _working = MobileNetworkSnapshot(
  modemPath: '/modem/0',
  simPresence: MobileSimPresence.present,
  registered: true,
  connected: true,
  managerAvailable: true,
  enabled: true,
  hardwareEnabled: true,
  strength: 50,
  technology: '5G',
);

/// The middle of a text's painted capitals.
double _capMiddle(WidgetTester tester, String text, double fontSize) {
  final finder = find.text(text);
  final painter = TextPainter(
    text: tester
        .widget<RichText>(
          find.descendant(of: finder, matching: find.byType(RichText)),
        )
        .text,
    textDirection: TextDirection.ltr,
  )..layout();
  addTearDown(painter.dispose);
  // The paragraph paints its baseline on a whole logical pixel.
  final baseline = painter
      .computeDistanceToActualBaseline(TextBaseline.alphabetic)
      .roundToDouble();
  return tester.getRect(finder).top +
      baseline -
      StatusRowMetrics.capHeight * fontSize / 2;
}

void main() {
  // 1.1 is the status bar's scale.
  for (final scale in [1.1, 2.0]) {
    testWidgets('status row marks share one height, centre line and gap '
        'at scale $scale', (tester) async {
      final updates = StreamController<MobileNetworkSnapshot>();
      addTearDown(updates.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            networkConnectivityProvider.overrideWith(_ConnectedWifi.new),
            mobileNetworkProvider.overrideWith((ref) => updates.stream),
          ],
          child: DenialLocalizationScope(
            locale: const Locale('en'),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: StatusCluster(
                  battery: const BatteryStatus(capacity: 52, charging: true),
                  scale: scale,
                ),
              ),
            ),
          ),
        ),
      );
      updates.add(_working);
      await tester.pump();
      await tester.pump();

      final icon = StatusRowMetrics.iconHeight * scale;
      final gap = StatusRowMetrics.gap * scale;
      final labelGap = StatusRowMetrics.labelGap * scale;
      final bars = tester.getRect(find.byType(SignalGlyph));
      final wifi = tester.getRect(find.byType(WifiStatusIcon));
      final battery = tester.getRect(
        find.descendant(
          of: find.byType(BatteryMark),
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_BatteryCapsule',
          ),
        ),
      );
      final technology = tester.getRect(find.text('5G'));
      final percent = tester.getRect(find.text('52%'));

      for (final rect in [bars, wifi, battery]) {
        expect(rect.height, closeTo(icon, 0.001));
        expect(rect.center.dy, closeTo(bars.center.dy, 0.001));
      }
      expect(
        _capMiddle(tester, '5G', 11 * scale),
        closeTo(bars.center.dy, 0.001),
      );
      expect(
        _capMiddle(tester, '52%', 12.5 * 1.18),
        closeTo(bars.center.dy, 0.001),
      );

      expect(technology.left - bars.right, closeTo(labelGap, 0.001));
      expect(wifi.left - technology.right, closeTo(gap, 0.001));
      expect(percent.left - wifi.right, closeTo(gap, 0.001));
      expect(battery.left - percent.right, closeTo(labelGap, 0.001));
    });
  }
}
