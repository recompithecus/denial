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

/// A value for a finger and one for a pointer.
@immutable
class ShellByInput<T extends Object> {
  const ShellByInput({required this.touch, required this.pointer});

  /// The same for both.
  const ShellByInput.both(T value) : touch = value, pointer = value;

  final T touch;
  final T pointer;

  T of(ShellDensity density) => switch (density) {
    ShellDensity.touch => touch,
    ShellDensity.pointer => pointer,
  };

  @override
  bool operator ==(Object other) =>
      other is ShellByInput<T> &&
      other.touch == touch &&
      other.pointer == pointer;

  @override
  int get hashCode => Object.hash(touch, pointer);
}
