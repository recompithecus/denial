part of 'shell_theme.dart';

/// The parameters of a full-strength glass material, apart from its frost, in
/// the units of [ImageFilterConfig.glass]. [lightAngle] is in radians.
@immutable
class WindowGlassShading {
  const WindowGlassShading({
    required this.thickness,
    required this.refraction,
    required this.dispersion,
    required this.saturation,
    required this.tint,
    required this.tintStrength,
    required this.brightness,
    required this.lightAngle,
    required this.lightIntensity,
    required this.edgeStrength,
    required this.bevelWidthScale,
    required this.refractionDepthScale,
    required this.rimWidth,
    required this.rimFalloff,
    required this.oppositeLightStrength,
  });

  final double thickness;
  final double refraction;
  final double dispersion;
  final double saturation;
  final Color tint;
  final double tintStrength;
  final double brightness;
  final double lightAngle;
  final double lightIntensity;
  final double edgeStrength;
  final double bevelWidthScale;
  final double refractionDepthScale;
  final double rimWidth;
  final double rimFalloff;
  final double oppositeLightStrength;

  /// The same material at another depth, for a control much smaller than a
  /// window: at a window's depth its bevel would span the whole control and
  /// refract the backdrop from well beyond it.
  WindowGlassShading withThickness(double thickness) => WindowGlassShading(
    thickness: thickness,
    refraction: refraction,
    dispersion: dispersion,
    saturation: saturation,
    tint: tint,
    tintStrength: tintStrength,
    brightness: brightness,
    lightAngle: lightAngle,
    lightIntensity: lightIntensity,
    edgeStrength: edgeStrength,
    bevelWidthScale: bevelWidthScale,
    refractionDepthScale: refractionDepthScale,
    rimWidth: rimWidth,
    rimFalloff: rimFalloff,
    oppositeLightStrength: oppositeLightStrength,
  );

  @override
  bool operator ==(Object other) =>
      other is WindowGlassShading &&
      other.thickness == thickness &&
      other.refraction == refraction &&
      other.dispersion == dispersion &&
      other.saturation == saturation &&
      other.tint == tint &&
      other.tintStrength == tintStrength &&
      other.brightness == brightness &&
      other.lightAngle == lightAngle &&
      other.lightIntensity == lightIntensity &&
      other.edgeStrength == edgeStrength &&
      other.bevelWidthScale == bevelWidthScale &&
      other.refractionDepthScale == refractionDepthScale &&
      other.rimWidth == rimWidth &&
      other.rimFalloff == rimFalloff &&
      other.oppositeLightStrength == oppositeLightStrength;

  @override
  int get hashCode => Object.hash(
    thickness,
    refraction,
    dispersion,
    saturation,
    tint,
    tintStrength,
    brightness,
    lightAngle,
    lightIntensity,
    edgeStrength,
    bevelWidthScale,
    refractionDepthScale,
    rimWidth,
    rimFalloff,
    oppositeLightStrength,
  );
}
