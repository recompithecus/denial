import 'package:flutter/foundation.dart';

import 'shell_density.dart';

/// A theme's spacing: one unit per density. Every padding, margin, gap and
/// offset is a step of it.
@immutable
class ShellSpaceScale {
  const ShellSpaceScale({required this.touchUnit, required this.pointerUnit});

  /// Denial's unit: the home grid's gutter and inset, 22 for touch.
  static const ShellSpaceScale denial = ShellSpaceScale(
    touchUnit: 22,
    pointerUnit: 12,
  );

  final double touchUnit;
  final double pointerUnit;

  ShellSpace of(ShellDensity density) => ShellSpace(switch (density) {
    ShellDensity.touch => touchUnit,
    ShellDensity.pointer => pointerUnit,
  });
}

/// The seven steps of one unit, and the roles that use them.
@immutable
class ShellSpace {
  const ShellSpace(this.unit);

  final double unit;

  double get xxs => unit / 8;
  double get xs => unit / 4;
  double get s => unit / 2;
  double get sm => unit * 3 / 4;
  double get m => unit;
  double get l => unit * 3 / 2;
  double get xl => unit * 2;

  /// Content to its group's edge, the same on all four sides.
  double get inset => m;

  /// A page to the window's side.
  double get edge => m;

  /// One group to the next.
  double get gapGroup => m;

  /// A group to the next section's label.
  double get labelAbove => xl;

  /// A section's label to its group.
  double get labelBelow => s;

  /// The top of a page under its bar.
  double get pageTop => s;

  /// A row's words to the control under them.
  double get gapControl => s;

  /// A glyph or value to the words beside it.
  double get gapGlyph => sm;

  /// A title to its detail line.
  double get gapLine => xxs;

  /// The top and bottom of a floating panel's list.
  double get panelPad => s;

  @override
  bool operator ==(Object other) => other is ShellSpace && other.unit == unit;

  @override
  int get hashCode => unit.hashCode;
}
