import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/effects.dart' show ShellBackdropBlur;
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../notification_banner.dart' show mobileCardDecoration, mobileCardGlass;
import 'screenshot_preview_fill.dart';

/// [glassBlurs] for [theme].
bool bannerGlassBlurs(ShellThemeData theme) => glassBlurs(
  mode: theme.transparencyMode,
  panelOpacity: theme.effectivePanelOpacity,
  sigma: theme.backdropBlurSigma,
);

/// The card's fill and edge: a banner's on the same screen, the phone's card
/// or the desk's panel. Where the theme gives a banner no blur, the fill is
/// opaque, so the card's text never stands over sharp content.
BoxDecoration screenshotPreviewDecoration(
  BuildContext context, {
  required bool mobile,
}) {
  final theme = ShellTheme.of(context);
  final radius = BorderRadius.circular(theme.panelRadius);
  if (!bannerGlassBlurs(theme)) return opaqueCardDecoration(context, radius);
  if (mobile) return mobileCardDecoration(context, radius, floating: true);
  final colors = theme.colors;
  return BoxDecoration(
    gradient: theme.panelGradient(
      colors.panelBackground,
      colors.panelBackgroundBottom,
    ),
    borderRadius: radius,
    border: context.floatingBorder,
  );
}

/// The card's surface, built as the banners on the same screen build
/// theirs: the fill over the phone card's glass, or the desk banner's blur.
/// [fade] fades glass and fill together without isolating the blur in an
/// opacity group, which would leave nothing behind it to blur.
///
/// Its colours are the theme's checked ones, as those of the actions on it: a
/// panel may run between two colours with a middle no ink is read on.
class ScreenshotPreviewSurface extends StatelessWidget {
  const ScreenshotPreviewSurface({
    required this.mobile,
    this.fade,
    this.child,
    super.key,
  });

  final bool mobile;
  final Animation<double>? fade;
  final Widget? child;

  @override
  Widget build(BuildContext context) =>
      ShellCheckedControls(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final radius = BorderRadius.circular(theme.panelRadius);
    final surface = DecoratedBox(
      decoration: screenshotPreviewDecoration(context, mobile: mobile),
      child: child ?? const SizedBox.expand(),
    );
    if (mobile) {
      return mobileCardGlass(
        context,
        surface: surface,
        radius: radius,
        floating: true,
        fade: fade,
      );
    }
    return ShellFloating(
      borderRadius: radius,
      opacity: fade ?? kAlwaysCompleteAnimation,
      child: ShellBackdropBlur(
        separateChild: true,
        blur: theme.effectivePanelOpacity < 1.0,
        borderRadius: radius,
        opacity: fade,
        child: surface,
      ),
    );
  }
}

/// A card's fill that nothing behind shows through: the panel's colours at
/// full opacity, with the hairline.
BoxDecoration opaqueCardDecoration(BuildContext context, BorderRadius radius) {
  final colors = context.shellColors;
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        colors.panelBackground.withValues(alpha: 1),
        colors.panelBackgroundBottom.withValues(alpha: 1),
      ],
    ),
    borderRadius: radius,
    border: context.floatingBorder,
  );
}
