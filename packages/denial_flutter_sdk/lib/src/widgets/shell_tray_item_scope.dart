import 'package:flutter/widgets.dart';

/// What the host tells a surface about one tray item it lays out.
@immutable
class ShellTrayItemView {
  const ShellTrayItemView({
    required this.title,
    required this.icon,
    required this.menuOpen,
    required this.focused,
  });

  /// The item's name, as a screen reader says it.
  final String title;

  /// Its icon as the host draws it, dimmed or marked with the item's status.
  final Widget icon;
  final bool menuOpen;

  /// It has the keyboard's focus, and focus shows.
  final bool focused;
}

/// Lets a surface lay out the tray items `ShellTrayServices.buildSystemTray`
/// builds below it: as squares of a bar's full height, or as rows with
/// names. The host keeps each item's icon, clicks and menu; what [builder]
/// returns is the item's area to hit, and items stand side by side without
/// a gap. Each can then be reached and pressed with the keyboard too, and
/// its menu opens beside the item rather than at the pointer, headed by the
/// item's name and in the theme's pointer sizes.
///
/// Without one the host draws its own small icons.
class ShellTrayItemScope extends InheritedWidget {
  const ShellTrayItemScope({
    required this.builder,
    required this.menuAlignment,
    required this.menuOffset,
    this.icon = 18,
    this.onActivated,
    required super.child,
    super.key,
  });

  final Widget Function(BuildContext context, ShellTrayItemView item) builder;

  /// The corner of the item its menu hangs from, and how far from it.
  final AlignmentGeometry menuAlignment;
  final Offset menuOffset;

  /// The size of an item's icon. [ShellTrayItemView.icon] is 4 larger, the
  /// room for the dot of an app that asks for the user.
  final double icon;

  /// An item, or an entry of its menu, was picked.
  final VoidCallback? onActivated;

  static ShellTrayItemScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellTrayItemScope>();

  @override
  bool updateShouldNotify(ShellTrayItemScope oldWidget) =>
      builder != oldWidget.builder ||
      menuAlignment != oldWidget.menuAlignment ||
      menuOffset != oldWidget.menuOffset ||
      icon != oldWidget.icon ||
      onActivated != oldWidget.onActivated;
}
