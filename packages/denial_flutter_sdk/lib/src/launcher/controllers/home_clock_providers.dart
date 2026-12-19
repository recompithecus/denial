import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../platform/bridge/weather_client.dart';
import '../../platform/denial_bridge_provider.dart';
import '../../settings/settings_controller.dart';
import '../../state/system_status.dart';
import '../launcher_providers.dart';
import '../models/home_clock_info.dart';

final weatherProvider = StreamProvider<ShellWeatherSnapshot>((ref) async* {
  final bridge = ref.watch(denialBridgeProvider);
  yield bridge.currentWeather;
  yield* bridge.weatherStates;
});

final homeClockProvider = Provider<HomeClockInfo>((ref) {
  final locale = HomeClockInfo.localeFromEnvironment(
    ref.watch(runtimePathsProvider).environment,
  );
  final temperatureUnit = ref.watch(
    shellSettingsProvider.select(
      (settings) => settings.localization.temperatureUnit,
    ),
  );
  final weather =
      ref.watch(weatherProvider).value ?? ShellWeatherSnapshot.unavailable;
  return HomeClockInfo.fromShell(
    now: ref.watch(clockProvider).value ?? DateTime.now(),
    locale: locale,
    power: ref.watch(effectivePowerStatusProvider),
    weather: weather,
    temperatureUnit: temperatureUnit,
  );
}, isAutoDispose: true);
