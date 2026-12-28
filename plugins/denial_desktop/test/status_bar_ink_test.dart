import 'package:denial_desktop/src/widgets/shade/status_bar.dart';
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:test/test.dart';

void main() {
  const schemes = [ShellColorScheme.light, ShellColorScheme.dark];

  test('a dark app gets light ink and a light app dark ink in any theme', () {
    for (final colors in schemes) {
      expect(
        statusForegroundFor(colors, 0xff1a1917),
        ShellMediaColors.contrastLight,
      );
      expect(
        statusForegroundFor(colors, 0xfffafafa),
        ShellMediaColors.darkness,
      );
    }
  });

  test('no window, or one without a colour yet, keeps the theme', () {
    for (final colors in schemes) {
      expect(statusForegroundFor(colors, null), colors.textPrimary);
    }
  });

  test('the ink reads over every grey', () {
    for (var grey = 0; grey < 256; grey++) {
      final under = Color.fromARGB(255, grey, grey, grey);
      final ink = statusForegroundFor(ShellColorScheme.light, under.toARGB32());
      expect(
        BackdropSample.contrastRatio(
          ink.computeLuminance(),
          under.computeLuminance(),
        ),
        greaterThan(4.5),
        reason: 'grey $grey',
      );
    }
  });
}
