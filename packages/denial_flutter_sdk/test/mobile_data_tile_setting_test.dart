import 'package:denial_flutter_sdk/settings.dart';
import 'package:test/test.dart';

void main() {
  test('the Mobile data tile shows the cycle until today is chosen', () {
    final defaults = ShellSettings.fromJson(<String, dynamic>{});
    expect(defaults.mobileData.tileShows, MobileDataTileShows.cycle);
    final today = ShellSettings.fromJson(<String, dynamic>{
      'mobileData': <String, dynamic>{'tileShows': 'today'},
    });
    expect(today.mobileData.tileShows, MobileDataTileShows.today);
    expect(ShellSettings.fromJson(today.toJson()), today);
    expect(today.differenceFrom(defaults), <String, Object?>{
      'mobileData': <String, Object?>{'tileShows': 'today'},
    });
  });

  test('a value from a later version reads as the cycle', () {
    final later = ShellSettings.fromJson(<String, dynamic>{
      'mobileData': <String, dynamic>{'tileShows': 'week'},
    });
    expect(later.mobileData.tileShows, MobileDataTileShows.cycle);
  });
}
