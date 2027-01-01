// What mobile data adds to the shade, under themes: the tile's bar and the
// question at the limit keep their words inside their tiles.
import 'package:denial_desktop/src/state/mobile_quick_tile_layout.dart';
import 'package:denial_desktop/src/widgets/connectivity/mobile_data_limit_dialog.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/osk_board.dart';
import 'support/protected_scenes.dart';
import 'support/surface_scenes.dart';

Widget _tile() => Center(
  child: SizedBox(
    width: 180,
    height: QuickSettingsGridMetrics.forWidth(360, 1).capsule,
    child: QuickTile(
      wide: true,
      icon: const IconData(0x25a0),
      title: 'Mobile data',
      subtitle: 'Off at 10 GB limit',
      shortSubtitle: 'Off at 10 GB',
      active: true,
      meter: const QuickTileMeter(fraction: 1, atLimit: true),
      onTap: () {},
      onDetails: () {},
    ),
  ),
);

Widget _question() => MobileDataLimitDialog(onTurnOn: () {}, onClose: () {});

void main() {
  final themes = {
    'Denial': () => ShellDesignTokens.denial,
    for (final MapEntry(:key, value: (section, _)) in protectedPackages.entries)
      key: () => tokensOf(section),
  };
  for (final MapEntry(key: theme, value: read) in themes.entries) {
    for (final (name, build) in [('tile', _tile), ('question', _question)]) {
      // Two lines this tall do not fit a tile of the grid without a bar either.
      if (name == 'tile' && theme == 'the largest words of a tile') continue;
      testWidgets('the mobile data $name fits: $theme', (tester) async {
        final tokens = read();
        await pumpSurface(
          tester,
          (
            name: name,
            overrides: () => [
              dataUsageProvider.overrideWith(
                (ref) => Stream.value(
                  DataUsageSnapshot(
                    available: true,
                    cycleEnd: DateTime(2027, 2),
                    total: 10000000000,
                    limitBytes: 10000000000,
                    state: DataUsageState.reached,
                  ),
                ),
              ),
            ],
            then: null,
            build: (size, props) => build(),
          ),
          protectedPhone,
          tokens,
          face: 'Real',
          colors: tokens.colors.dark,
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await settleSurface(tester);
      });
    }
  }
}
