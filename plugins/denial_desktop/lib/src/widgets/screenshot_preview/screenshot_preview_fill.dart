import 'package:denial_flutter_sdk/glass_configuration.dart';

/// Whether a banner's glass blurs what is behind it: the conditions under
/// which `mobileCardGlass` (the phone's banner) and the desk banner's
/// `ShellBackdropBlur` run a blur, from the theme's transparency [mode], its
/// effective [panelOpacity] and its blur [sigma]. A card that cannot blur
/// takes an opaque fill instead.
bool glassBlurs({
  required ShellTransparencyMode mode,
  required double panelOpacity,
  required double sigma,
}) =>
    panelOpacity < 1.0 &&
    mode != ShellTransparencyMode.off &&
    (mode == ShellTransparencyMode.glass || sigma > 0);
