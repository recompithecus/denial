// The user's layer the sheet draws every theme under, so the two themes
// differ only in what a theme owns. These are Simon's settings
// (his saved Denial settings, copied here): they are
// user choices, not theme values, and the sheet names them as such.
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/painting.dart';

/// `appearance.customAccentColor`, with `accentSource: custom`.
const Color userAccent = Color(0xffd0bcff);

/// `appearance.interfaceCornerRadiusScale`.
const double userRoundness = 1.2;

/// `appearance.windowCornerRadiusScale`.
const double userWindowRoundness = 0.5;

/// `appearance.panelOpacity` and `appearance.cardOpacity`.
const double userPanelOpacity = 0.5;
const double userCardOpacity = 0.4421052631578947;

/// `appearance.transparencyMode`.
const ShellTransparencyMode userTransparency = ShellTransparencyMode.off;

/// The values above, as a map for the sheet's footer.
const Map<String, Object> userLayerJson = {
  'accentSource': 'custom',
  'customAccentColor': '#d0bcff',
  'interfaceCornerRadiusScale': userRoundness,
  'windowCornerRadiusScale': userWindowRoundness,
  'panelOpacity': userPanelOpacity,
  'cardOpacity': userCardOpacity,
  'transparencyMode': 'off',
  'fontFamily': '',
};

/// [tokens] under the user's layer, in [colors]' appearance.
ShellThemeData userLayer(
  ShellDesignTokens tokens,
  ShellColorScheme colors, {
  Color accent = userAccent,
  String fontFamily = '',
}) => ShellThemeData(
  colors: colors,
  accent: accent,
  fontFamily: fontFamily,
  cornerRadiusScale: userRoundness,
  windowCornerRadiusScale: userWindowRoundness,
  panelOpacity: userPanelOpacity,
  cardOpacity: userCardOpacity,
  transparencyMode: userTransparency,
  liquidAnimations: true,
  tokens: tokens,
);
