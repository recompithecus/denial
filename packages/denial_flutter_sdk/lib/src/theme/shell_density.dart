import 'package:flutter/widgets.dart';

/// How a surface is used: by a finger or by a pointer. Themes size type and
/// spacing for each. The input decides, never the device: the same window
/// is touch on a phone and pointer on a desk.
enum ShellDensity {
  touch,
  pointer;

  /// The density of the surface around [context]; touch without a
  /// [ShellDensityScope].
  static ShellDensity of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ShellDensityScope>()
          ?.density ??
      ShellDensity.touch;
}

/// Sets the [ShellDensity] of everything below it.
class ShellDensityScope extends InheritedWidget {
  const ShellDensityScope({
    required this.density,
    required super.child,
    super.key,
  });

  final ShellDensity density;

  @override
  bool updateShouldNotify(ShellDensityScope oldWidget) =>
      oldWidget.density != density;
}
