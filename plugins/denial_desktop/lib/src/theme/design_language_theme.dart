import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';

/// Simon's design language (DESIGN-LANGUAGE.md in the restyle's notes): one
/// focal point, tone instead of lines, two tiers of fill, two weights, one
/// spacing unit, radii from one base, and the accent only on what is on.
/// Picked by `appearance.theme: design-language`.
const ShellDesignTokens designLanguageTheme = ShellDesignTokens(
  id: 'design-language',
  // Inter-derived; 2nd in Denial's own fallback list.
  fontFamily: 'Adwaita Sans',
  type: ShellTypeScale(
    touch: ShellTypeSteps(
      display: ShellTypeStep(34, FontWeight.w500, height: 1.15),
      heading: ShellTypeStep(26, FontWeight.w500, height: 1.25),
      title: ShellTypeStep(20, FontWeight.w500, height: 1.25),
      body: ShellTypeStep(16, FontWeight.w400, height: 1.3),
      caption: ShellTypeStep(14, FontWeight.w400, height: 1.3),
    ),
    pointer: ShellTypeSteps(
      display: ShellTypeStep(22, FontWeight.w500, height: 1.15),
      heading: ShellTypeStep(17, FontWeight.w500, height: 1.25),
      title: ShellTypeStep(14, FontWeight.w500, height: 1.25),
      body: ShellTypeStep(12, FontWeight.w400, height: 1.3),
      caption: ShellTypeStep(12, FontWeight.w400, height: 1.3),
    ),
    regular: FontWeight.w400,
    medium: FontWeight.w500,
    roles: _roles,
  ),
  space: ShellSpaceScale(touchUnit: 22, pointerUnit: 12),
  // Recents, direction C of the recents mock-up as Simon decided it (21 Dec
  // 2026): the load as one strip of numbers under the card, a card's name
  // in the title step, the card shrinking so its name clears the status
  // bar, new samples written at once, and red (the destructive colour,
  // Denial's token) only past a bad point.
  recents: ShellRecentsTokens(
    load: ShellRecentsLoad.strip,
    cardLabel: null,
    cardFitsRoom: true,
    sampleBlend: Duration.zero,
  ),
  radii: ShellRadiusScale(
    // R = the chip radius; everything floating or grouped takes it, and the
    // same surfaces for a pointer take half.
    base: ShellRadii.chip,
    notification: ShellRadii.chip,
    tile: ShellRadii.chip,
    tileWide: ShellRadii.chip,
    pointerShare: 0.5,
    nestedShare: 0.55,
  ),
  states: ShellStateStyle(
    opaqueTiers: true,
    inFlowOutlines: false,
    highlightShare: 0.25,
    accentFills: false,
    pressTier: true,
    stateEchoes: false,
  ),
  motion: ShellMotionScale(
    microIn: Duration(milliseconds: 80),
    microOut: Duration(milliseconds: 60),
    quick: Duration(milliseconds: 150),
    settle: Duration(milliseconds: 200),
    structural: Duration(milliseconds: 300),
    spring: Motion.snappy,
    liquid: false,
  ),
  shade: ShellShadeTokens(
    tileRadius: ShellRadii.chip,
    title: TextStyle(
      fontSize: 18,
      height: 1.25,
      fontWeight: FontWeight.w500,
      decoration: TextDecoration.none,
    ),
    subtitle: TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w400,
      decoration: TextDecoration.none,
    ),
  ),
  accent: ShellAccentRule(contrast: 4.5),
  // The drawer's denser grid (Simon, mock-up direction D): icons 60 in
  // columns at most 88 wide, half a unit apart, at least five; names in the
  // caption step. The search field and its text stay Denial's.
  home: ShellHomeTokens(
    drawer: ShellDrawerTokens(
      icon: 60,
      tileMaxWidth: 88,
      minColumns: 5,
      columnGap: 11,
      label: TextStyle(
        fontFamilyFallback: ShellText.fallbackFontFamilies,
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        decoration: TextDecoration.none,
      ),
    ),
  ),
);

/// Denial's named text roles in two weights: the sizes stay, the clocks and
/// labels lose their bold, the system bar leaves the monospace face for the
/// UI face with tabular figures, and nothing is tracked.
const ShellTextRoles _roles = ShellTextRoles(
  base: ShellText.base,
  statusClock: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 18,
    height: 1,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
    decoration: TextDecoration.none,
  ),
  systemBarValue: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 13,
    height: 1,
    leadingDistribution: TextLeadingDistribution.even,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
    decoration: TextDecoration.none,
  ),
  systemBarCaption: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 11,
    height: 1,
    leadingDistribution: TextLeadingDistribution.even,
    fontWeight: FontWeight.w400,
    decoration: TextDecoration.none,
  ),
  shadeClock: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 64,
    height: 1,
    fontWeight: FontWeight.w400,
    fontFeatures: [FontFeature.tabularFigures()],
    decoration: TextDecoration.none,
  ),
  shadeDate: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 16,
    height: 1,
    fontWeight: FontWeight.w400,
    decoration: TextDecoration.none,
  ),
  // The lock clock keeps its light stretched face: the one thing Denial's
  // look owns.
  lockClock: ShellText.lockClock,
  lockDate: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 24,
    height: 1.15,
    fontWeight: FontWeight.w400,
    decoration: TextDecoration.none,
  ),
  lockStatus: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 18,
    height: 1.1,
    fontWeight: FontWeight.w400,
    decoration: TextDecoration.none,
  ),
  lockChip: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 12,
    height: 1,
    fontWeight: FontWeight.w500,
    decoration: TextDecoration.none,
  ),
  cardTitle: TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    decoration: TextDecoration.none,
  ),
);
