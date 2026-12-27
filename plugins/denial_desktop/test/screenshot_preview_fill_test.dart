import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_fill.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:test/test.dart';

void main() {
  bool blurs(
    ShellTransparencyMode mode, {
    double panelOpacity = 0.6,
    double sigma = 8,
  }) => glassBlurs(mode: mode, panelOpacity: panelOpacity, sigma: sigma);

  test('translucent glass blurs in blur and glass modes', () {
    expect(blurs(ShellTransparencyMode.blur), isTrue);
    expect(blurs(ShellTransparencyMode.glass), isTrue);
    // Glass has a blur of its own whatever the blur level.
    expect(blurs(ShellTransparencyMode.glass, sigma: 0), isTrue);
  });

  test('with transparency off, no blur level or opaque panels, none', () {
    // The card is then opaque: its text never stands over sharp content.
    expect(blurs(ShellTransparencyMode.off), isFalse);
    expect(blurs(ShellTransparencyMode.blur, sigma: 0), isFalse);
    expect(blurs(ShellTransparencyMode.blur, panelOpacity: 1), isFalse);
  });
}
