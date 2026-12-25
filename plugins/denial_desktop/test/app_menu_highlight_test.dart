import 'package:denial_desktop/src/launcher/app_menu_style.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:test/test.dart';

const _denial = ShellThemeData();

void main() {
  group('An app menu row highlight', () {
    test('stands a quarter unit in, so neighbours leave half a unit', () {
      for (final (metrics, gap) in [
        (AppMenuMetrics.phone, 11.0),
        (AppMenuMetrics.desk, 6.0),
      ]) {
        // Rows touch: the space between two highlighted neighbours is the
        // lower row's inset plus the upper row's.
        expect(metrics.highlightInset(_denial) * 2, gap);
        expect(metrics.highlightInset(_denial) * 2, metrics.unit / 2);
      }
    });

    test('stands in as far as the theme says, for each input', () {
      const theme = ShellThemeData(
        tokens: ShellDesignTokens(
          id: 'pill',
          states: ShellStateStyle(
            highlightInset: ShellByInput(touch: 8, pointer: 2),
          ),
        ),
      );
      expect(AppMenuMetrics.phone.highlightInset(theme), 8);
      expect(AppMenuMetrics.desk.highlightInset(theme), 2);
      expect(theme.highlightInset(ShellDensity.pointer), 2);
    });

    test('follows the menu curve and keeps at least 0.55 of it', () {
      const phone = AppMenuMetrics.phone;
      // Roundness 1.2: the menu is 25.2, the fill 25.2 - 5.5.
      expect(phone.highlightRadius(_denial, 25.2), closeTo(19.7, 1e-9));
      // A square-ish menu still rounds its fill by the nested share.
      expect(phone.highlightRadius(_denial, 8), closeTo(4.4, 1e-9));
      expect(phone.highlightRadius(_denial, 0), 0);
      const desk = AppMenuMetrics.desk;
      expect(desk.highlightRadius(_denial, 12.6), closeTo(9.6, 1e-9));
    });
  });
}
