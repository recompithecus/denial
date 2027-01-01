import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import '../home_grid_geometry.dart';
import 'home_item_icon.dart';

import 'package:denial_flutter_sdk/motion.dart';

/// An app or folder as home shows it: its icon over its name.
class HomeAppTile extends StatelessWidget {
  const HomeAppTile({
    super.key,
    required this.item,
    required this.iconSize,
    required this.labelSize,
    this.merging = false,
    this.inFlight = false,
    this.allowMerge = true,
    this.showLabel = true,
  });

  final HomeGridItem item;

  /// The size of its icon, centered in [HomeTileMetrics.iconBox].
  final double iconSize;

  /// The text size of its name.
  final double labelSize;

  /// A dragged app rests on this one: a folder plate grows behind it.
  final bool merging;

  /// A window transition draws its icon and name in its place.
  final bool inFlight;

  /// Whether this tile can receive a dragged app to form a folder.
  final bool allowMerge;

  /// Its name under the icon; off, the icon alone (the drawer's choice).
  final bool showLabel;

  static String nameOf(BuildContext context, HomeGridItem item) =>
      item.folderName ??
      item.localApp?.titleFor(context) ??
      item.app?.name ??
      '';

  /// Keeps white labels legible over any wallpaper.
  static List<Shadow> labelShadowsOf(BuildContext context) => [
    Shadow(
      color: ShellMediaColors.shadow,
      blurRadius: context.shellTokens.home.labelShadowBlur,
      offset: const Offset(0, 1),
    ),
  ];

  /// An icon's name: the theme's label in light ink, over its shadow; the
  /// user's label size applies on top. On a [HomeTileGround] the light ink
  /// cannot be read on, another without one. Inside a [HomeTileLabelScope],
  /// the scope's style.
  static TextStyle labelStyleOf(BuildContext context) {
    final scoped = HomeTileLabelScope.maybeOf(context);
    if (scoped != null) return scoped;
    const light = ShellMediaColors.lightForeground;
    final ground = HomeTileGround.maybeOf(context);
    final ink = ground == null
        ? light
        : context.shellTheme.inkOn(light, [ground]);
    return context.shellTokens.home.label.copyWith(
      color: ink,
      shadows: ink == light ? labelShadowsOf(context) : const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = nameOf(context, item);
    // A folder's panel may draw its names at a size of its own.
    final labelSize =
        HomeTileLabelScope.maybeOf(context)?.fontSize ?? this.labelSize;
    return Semantics(
      button: true,
      label: item.isFolder
          ? context.l10n.homeFolderApps(name, item.folderApps.length)
          : name,
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox.square(
            dimension: HomeTileMetrics.iconBox,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (allowMerge && item.isApp)
                  _MergePlate(visible: merging, iconSize: iconSize),
                if (!inFlight)
                  SizedBox.square(
                    dimension: iconSize,
                    child: allowMerge && item.isFolder
                        ? AnimatedScale(
                            // A folder about to take an app swells to receive it.
                            scale: merging ? 1.1 : 1,
                            duration: Motion.scaled(
                              const Duration(milliseconds: 160),
                            ),
                            curve: Motion.standard,
                            child: HomeItemIcon(item: item),
                          )
                        : HomeItemIcon(item: item),
                  ),
              ],
            ),
          ),
          if (showLabel) ...[
            const SizedBox(height: HomeTileMetrics.labelGap),
            SizedBox(
              height: HomeTileMetrics.label,
              child: inFlight ? null : HomeTileName(name, size: labelSize),
            ),
          ],
        ],
      ),
    );
  }
}

/// Names drawn in [style] (its ink and shadows as they are) for the tiles
/// below, in place of home's: an open folder's panel draws its own. A
/// [TextStyle.fontSize] in it wins over the user's label size.
class HomeTileLabelScope extends InheritedWidget {
  const HomeTileLabelScope({
    super.key,
    required this.style,
    required super.child,
  });

  final TextStyle style;

  static TextStyle? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeTileLabelScope>()?.style;

  @override
  bool updateShouldNotify(HomeTileLabelScope oldWidget) =>
      style != oldWidget.style;
}

/// The colour the tiles below lie on, where that is a theme's and not the
/// wallpaper: a theme may give its dark sheet any.
class HomeTileGround extends InheritedWidget {
  const HomeTileGround({super.key, required this.color, required super.child});

  final Color color;

  static Color? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeTileGround>()?.color;

  @override
  bool updateShouldNotify(HomeTileGround oldWidget) => color != oldWidget.color;
}

/// A tile's name, in [HomeTileMetrics.labelRectIn] of its cell.
class HomeTileName extends StatelessWidget {
  const HomeTileName(this.name, {super.key, required this.size});

  final String name;
  final double size;

  /// The height of a name on two lines, the most it gets.
  static double heightAt(BuildContext context, double size) =>
      size * (context.shellTokens.home.label.height ?? 1.06) * 2;

  @override
  Widget build(BuildContext context) {
    // Larger names reach into the gap below; the grid stays.
    return OverflowBox(
      alignment: Alignment.topCenter,
      minWidth: 0,
      maxHeight: double.infinity,
      child: Text(
        name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: HomeAppTile.labelStyleOf(context).copyWith(fontSize: size),
      ),
    );
  }
}

/// The folder plate that grows behind an app a dragged app rests on.
class _MergePlate extends StatelessWidget {
  const _MergePlate({required this.visible, required this.iconSize});

  final bool visible;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: Motion.scaled(const Duration(milliseconds: 140)),
      child: AnimatedScale(
        scale: visible ? 1 : 0.86,
        duration: Motion.scaled(const Duration(milliseconds: 200)),
        curve: Curves.easeOutBack,
        child: SizedBox.square(
          dimension: iconSize * 1.18,
          child: const HomeFolderPlate(),
        ),
      ),
    );
  }
}
