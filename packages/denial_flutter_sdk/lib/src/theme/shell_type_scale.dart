import 'package:flutter/widgets.dart';

import 'shell_density.dart';
import 'tokens.dart';

/// One step of a type scale: a size, a weight and a line height.
@immutable
class ShellTypeStep {
  const ShellTypeStep(this.size, this.weight, {this.height});

  final double size;
  final FontWeight weight;

  /// The line height as a multiple of [size]; null keeps the face's own.
  final double? height;

  /// The step as a colourless text style on the shell's fallback families.
  TextStyle get style => TextStyle(
    fontFamilyFallback: ShellText.fallbackFontFamilies,
    fontSize: size,
    fontWeight: weight,
    height: height,
    decoration: TextDecoration.none,
  );
}

/// The five steps of one density, largest first.
@immutable
class ShellTypeSteps {
  const ShellTypeSteps({
    required this.display,
    required this.heading,
    required this.title,
    required this.body,
    required this.caption,
  });

  /// One per screen at most: a tall title.
  final ShellTypeStep display;

  /// A screen's or panel's name.
  final ShellTypeStep heading;

  /// What you act on: row titles, menu options, tile names.
  final ShellTypeStep title;

  /// Details, values, section labels.
  final ShellTypeStep body;

  /// The smallest text: captions and key hints.
  final ShellTypeStep caption;
}

/// The colourless prototypes of the shell's named text roles. A theme
/// changes them as a set; [ShellTextTheme] colours them.
@immutable
class ShellTextRoles {
  const ShellTextRoles({
    required this.base,
    required this.statusClock,
    required this.systemBarValue,
    required this.systemBarCaption,
    required this.shadeClock,
    required this.shadeDate,
    required this.lockClock,
    required this.lockDate,
    required this.lockStatus,
    required this.lockChip,
    required this.cardTitle,
  });

  /// Denial's own roles, [ShellText].
  static const ShellTextRoles denial = ShellTextRoles(
    base: ShellText.base,
    statusClock: ShellText.statusClock,
    systemBarValue: ShellText.systemBarValue,
    systemBarCaption: ShellText.systemBarCaption,
    shadeClock: ShellText.shadeClock,
    shadeDate: ShellText.shadeDate,
    lockClock: ShellText.lockClock,
    lockDate: ShellText.lockDate,
    lockStatus: ShellText.lockStatus,
    lockChip: ShellText.lockChip,
    cardTitle: ShellText.cardTitle,
  );

  final TextStyle base;
  final TextStyle statusClock;
  final TextStyle systemBarValue;
  final TextStyle systemBarCaption;
  final TextStyle shadeClock;
  final TextStyle shadeDate;
  final TextStyle lockClock;
  final TextStyle lockDate;
  final TextStyle lockStatus;
  final TextStyle lockChip;
  final TextStyle cardTitle;
}

/// A theme's type: a scale of steps for touch and for pointer, the two
/// weights that mark a role, and the named roles of [ShellText].
@immutable
class ShellTypeScale {
  const ShellTypeScale({
    required this.touch,
    required this.pointer,
    required this.regular,
    required this.medium,
    this.roles = ShellTextRoles.denial,
  });

  /// Denial's scale: the sizes and weights its shell uses most.
  static const ShellTypeScale denial = ShellTypeScale(
    touch: ShellTypeSteps(
      display: ShellTypeStep(28, FontWeight.w600),
      heading: ShellTypeStep(20, FontWeight.w600),
      title: ShellTypeStep(16, FontWeight.w600),
      body: ShellTypeStep(14, FontWeight.w400),
      caption: ShellTypeStep(12, FontWeight.w400),
    ),
    pointer: ShellTypeSteps(
      display: ShellTypeStep(21, FontWeight.w600),
      heading: ShellTypeStep(17, FontWeight.w600),
      title: ShellTypeStep(14, FontWeight.w600),
      body: ShellTypeStep(13, FontWeight.w400),
      caption: ShellTypeStep(11, FontWeight.w400),
    ),
    regular: FontWeight.w400,
    medium: FontWeight.w600,
  );

  final ShellTypeSteps touch;
  final ShellTypeSteps pointer;

  /// Everything you read.
  final FontWeight regular;

  /// Names you act on.
  final FontWeight medium;
  final ShellTextRoles roles;

  ShellTypeSteps of(ShellDensity density) => switch (density) {
    ShellDensity.touch => touch,
    ShellDensity.pointer => pointer,
  };
}
