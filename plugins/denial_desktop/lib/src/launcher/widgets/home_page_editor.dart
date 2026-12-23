import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import '../home_grid_geometry.dart';
import 'home_grid_page.dart';

/// Home's pages as cards, opened by a long press on home's background: a
/// tap goes to a page, the round button over a card removes it, the last
/// card adds one. Below them, the drawer, where new apps go while it is on,
/// and the shared bottom row.
class HomePageEditor extends StatelessWidget {
  const HomePageEditor({
    super.key,
    required this.slots,
    required this.geometry,
    required this.pageCount,
    required this.page,
    required this.drawer,
    required this.newAppsOnHome,
    required this.keyboardOnOpen,
    required this.showLabels,
    required this.sharedBottomRow,
    required this.onOpenPage,
    required this.onAddPage,
    required this.onRemovePage,
    required this.onDrawer,
    required this.onNewAppsOnHome,
    required this.onKeyboardOnOpen,
    required this.onShowLabels,
    required this.onSharedBottomRow,
    required this.onOpenWidgets,
    required this.onDone,
  });

  final List<HomeGridItem?> slots;
  final HomeGridGeometry geometry;
  final int pageCount;
  final int page;
  final bool drawer;
  final bool newAppsOnHome;
  final bool keyboardOnOpen;
  final bool showLabels;
  final bool sharedBottomRow;
  final ValueChanged<int> onOpenPage;
  final VoidCallback onAddPage;
  final ValueChanged<int> onRemovePage;
  final ValueChanged<bool> onDrawer;
  final ValueChanged<bool> onNewAppsOnHome;
  final ValueChanged<bool> onKeyboardOnOpen;
  final ValueChanged<bool> onShowLabels;
  final ValueChanged<bool> onSharedBottomRow;
  final VoidCallback onOpenWidgets;
  final VoidCallback onDone;

  /// The share of the editor's height the switches may take.
  static const double _islandShare = 0.7;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final l10n = context.l10n;
    final look = context.shellTokens.home.editor;
    // Cards keep the grid's shape at about half the screen's height.
    final cardHeight = math.min(size.height * 0.46, 620.0);
    final cardWidth = cardHeight * geometry.width / geometry.pageHeight;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDone,
      child: ColoredBox(
        color: ShellMediaColors.darkness.withValues(alpha: look.dim),
        child: Padding(
          padding: EdgeInsets.only(
            top: padding.top + look.top,
            bottom: look.bottom,
          ),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SizedBox(
                    height: cardHeight + _HomePageCard.overhangOf(context),
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      shrinkWrap: true,
                      padding: EdgeInsets.symmetric(
                        horizontal: look.cardsInset,
                      ),
                      children: [
                        for (var index = 0; index < pageCount; index++) ...[
                          _HomePageCard(
                            key: ValueKey('home-page-$index'),
                            size: Size(cardWidth, cardHeight),
                            current: index == page,
                            onTap: () => onOpenPage(index),
                            onRemove: pageCount > 1
                                ? () => onRemovePage(index)
                                : null,
                            child: _PageThumbnail(
                              slots: slots,
                              geometry: geometry,
                              page: index,
                            ),
                          ),
                          SizedBox(width: look.cardGap),
                        ],
                        _HomePageCard(
                          size: Size(cardWidth, cardHeight),
                          onTap: onAddPage,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ShellIcon(
                                  Icons.add_rounded,
                                  size: look.addGlyph,
                                  color: ShellMediaColors.lightForeground,
                                ),
                                SizedBox(height: look.addGap),
                                Text(
                                  l10n.homeEditorAddPage,
                                  style: ShellText.cardTitle.copyWith(
                                    color: ShellMediaColors.lightForeground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(height: look.islandGap),
              ConstrainedBox(
                // The switches take at most this share of the editor's
                // height and scroll beyond it, so the page cards always keep
                // room (a turned phone has five switches and Done).
                constraints: BoxConstraints(
                  maxHeight:
                      (size.height -
                          padding.top -
                          look.top -
                          look.bottom -
                          look.islandGap) *
                      _islandShare,
                ),
                child: _HomeEditorSettings(
                  drawer: drawer,
                  newAppsOnHome: newAppsOnHome,
                  keyboardOnOpen: keyboardOnOpen,
                  showLabels: showLabels,
                  sharedBottomRow: sharedBottomRow,
                  onDrawer: onDrawer,
                  onNewAppsOnHome: onNewAppsOnHome,
                  onKeyboardOnOpen: onKeyboardOnOpen,
                  onShowLabels: onShowLabels,
                  onSharedBottomRow: onSharedBottomRow,
                  onOpenWidgets: onOpenWidgets,
                  onDone: onDone,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A page's own items as home shows them.
class _PageThumbnail extends StatelessWidget {
  const _PageThumbnail({
    required this.slots,
    required this.geometry,
    required this.page,
  });

  final List<HomeGridItem?> slots;
  final HomeGridGeometry geometry;
  final int page;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: FittedBox(
        child: SizedBox(
          width: geometry.width,
          height: geometry.pageHeight,
          child: HomeGridPage(
            slots: slots,
            page: page,
            geometry: geometry,
            isThumbnail: true,
          ),
        ),
      ),
    );
  }
}

class _HomePageCard extends StatelessWidget {
  const _HomePageCard({
    super.key,
    required this.size,
    required this.onTap,
    required this.child,
    this.current = false,
    this.onRemove,
  });

  /// Room above a card for its remove button: half the button.
  static double overhangOf(BuildContext context) =>
      context.shellTokens.home.editor.removeSize / 2;

  final Size size;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final accent = ShellTheme.of(context).accentPalette;
    final look = context.shellTokens.home.editor;
    final radius = context.shellTheme.borderRadius(look.cardRadius);
    final removeOverhang = overhangOf(context);
    final removeSize = look.removeSize;
    final onRemove = this.onRemove;
    return SizedBox(
      width: size.width,
      height: size.height + removeOverhang,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: removeOverhang,
            height: size.height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: ShellMediaColors.lightForeground.withValues(
                    alpha: look.cardFill,
                  ),
                  borderRadius: radius,
                  border: Border.all(
                    color: current
                        ? accent.primary
                        : ShellMediaColors.lightForeground.withValues(
                            alpha: look.cardBorder,
                          ),
                    width: current
                        ? look.currentBorderWidth
                        : look.cardBorderWidth,
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(look.cardPadding),
                  child: child,
                ),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: removeOverhang - removeSize / 2,
              left: (size.width - removeSize) / 2,
              child: Semantics(
                button: true,
                label: context.l10n.homeEditorRemovePage,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onRemove,
                  child: Container(
                    width: removeSize,
                    height: removeSize,
                    decoration: BoxDecoration(
                      color: context.shellColors.surfaceContainerHighest,
                      shape: BoxShape.circle,
                      border: Border.all(color: context.shellColors.hairline),
                    ),
                    child: ShellIcon(
                      Icons.remove_rounded,
                      size: look.removeGlyph,
                      color: context.shellColors.panelText,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The drawer and bottom row switches, and Done, on one glass island.
class _HomeEditorSettings extends StatelessWidget {
  const _HomeEditorSettings({
    required this.drawer,
    required this.newAppsOnHome,
    required this.keyboardOnOpen,
    required this.showLabels,
    required this.sharedBottomRow,
    required this.onDrawer,
    required this.onNewAppsOnHome,
    required this.onKeyboardOnOpen,
    required this.onShowLabels,
    required this.onSharedBottomRow,
    required this.onOpenWidgets,
    required this.onDone,
  });

  final bool drawer;
  final bool newAppsOnHome;
  final bool keyboardOnOpen;
  final bool showLabels;
  final bool sharedBottomRow;
  final ValueChanged<bool> onDrawer;
  final ValueChanged<bool> onNewAppsOnHome;
  final ValueChanged<bool> onKeyboardOnOpen;
  final ValueChanged<bool> onShowLabels;
  final ValueChanged<bool> onSharedBottomRow;
  final VoidCallback onOpenWidgets;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final accent = theme.accentPalette;
    final l10n = context.l10n;
    final look = theme.tokens.home.editor;
    final radius = BorderRadius.circular(look.islandRadius);
    return GestureDetector(
      // Taps on the island stay on it.
      onTap: () {},
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: look.islandMaxWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: look.islandMargin),
          child: ShellFloating(
            borderRadius: radius,
            child: ShellBackdropBlur(
              separateChild: true,
              blur: theme.effectivePanelOpacity < 1.0,
              borderRadius: radius,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.panelColor(context.shellColors.panelBackground),
                  borderRadius: radius,
                  border: context.floatingBorder,
                ),
                child: SingleChildScrollView(
                  // A short screen scrolls the switches; the cards keep room.
                  child: Padding(
                    padding: look.islandPadding,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _HomeEditorSwitch(
                          icon: Icons.apps_rounded,
                          label: l10n.homeEditorDrawer,
                          detail: l10n.homeEditorDrawerDetail,
                          value: drawer,
                          onChanged: onDrawer,
                        ),
                        // Without the drawer every app is on home.
                        if (drawer)
                          _HomeEditorSwitch(
                            icon: Icons.add_to_home_screen_rounded,
                            label: l10n.homeEditorNewApps,
                            detail: l10n.homeEditorNewAppsDetail,
                            value: newAppsOnHome,
                            onChanged: onNewAppsOnHome,
                          ),
                        if (drawer)
                          _HomeEditorSwitch(
                            icon: Icons.keyboard_rounded,
                            label: l10n.homeEditorDrawerKeyboard,
                            detail: l10n.homeEditorDrawerKeyboardDetail,
                            value: keyboardOnOpen,
                            onChanged: onKeyboardOnOpen,
                          ),
                        if (drawer)
                          _HomeEditorSwitch(
                            icon: Icons.label_outline_rounded,
                            label: l10n.homeEditorDrawerNames,
                            detail: l10n.homeEditorDrawerNamesDetail,
                            value: showLabels,
                            onChanged: onShowLabels,
                          ),
                        _HomeEditorSwitch(
                          icon: Icons.dock_rounded,
                          label: l10n.homeEditorSharedRow,
                          detail: l10n.homeEditorSharedRowDetail,
                          value: sharedBottomRow,
                          onChanged: onSharedBottomRow,
                        ),
                        _HomeEditorAction(
                          icon: Icons.widgets_rounded,
                          label: l10n.homeEditorWidgets,
                          detail: l10n.homeEditorWidgetsDetail,
                          onTap: onOpenWidgets,
                        ),
                        SizedBox(height: look.doneGap),
                        Semantics(
                          button: true,
                          label: l10n.homeEditorDone,
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onDone,
                            child: Container(
                              height: look.doneHeight,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: accent.primary,
                                borderRadius: BorderRadius.circular(
                                  look.doneHeight / 2,
                                ),
                              ),
                              child: Text(
                                l10n.homeEditorDone,
                                style: ShellText.cardTitle.copyWith(
                                  color: accent.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeEditorSwitch extends StatelessWidget {
  const _HomeEditorSwitch({
    required this.icon,
    required this.label,
    required this.detail,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = ShellTheme.of(context).accentPalette;
    final colors = context.shellColors;
    final look = context.shellTokens.home.editor;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Motion.tile;
    return Semantics(
      toggled: value,
      label: label,
      hint: detail,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: look.rowPadding),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: value ? accent.container : colors.chip,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: look.rowPlate,
                  child: ShellIcon(
                    icon,
                    size: look.rowGlyph,
                    color: value ? accent.onContainer : colors.panelText,
                  ),
                ),
              ),
              SizedBox(width: look.rowGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: ShellText.cardTitle.copyWith(
                        color: colors.panelText,
                      ),
                    ),
                    SizedBox(height: look.lineGap),
                    Text(
                      detail,
                      style: ShellText.base
                          .merge(look.detail)
                          .copyWith(color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              SizedBox(width: look.rowGap),
              AnimatedContainer(
                duration: duration,
                curve: Motion.md3EmphasizedDecelerate,
                width: look.switchSize.width,
                height: look.switchSize.height,
                padding: EdgeInsets.all(look.switchPadding),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: value ? accent.primary : colors.chip,
                  borderRadius: BorderRadius.circular(
                    look.switchSize.height / 2,
                  ),
                  border: Border.all(
                    color: value ? accent.primary : colors.hairline,
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: value ? accent.onPrimary : colors.panelText,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(dimension: look.knob),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeEditorAction extends StatelessWidget {
  const _HomeEditorAction({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final look = context.shellTokens.home.editor;
    return Semantics(
      button: true,
      label: label,
      hint: detail,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: look.rowPadding),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.chip,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: look.rowPlate,
                  child: ShellIcon(
                    icon,
                    size: look.rowGlyph,
                    color: colors.panelText,
                  ),
                ),
              ),
              SizedBox(width: look.rowGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: ShellText.cardTitle.copyWith(
                        color: colors.panelText,
                      ),
                    ),
                    SizedBox(height: look.lineGap),
                    Text(
                      detail,
                      style: ShellText.base
                          .merge(look.detail)
                          .copyWith(color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              SizedBox(width: look.rowGap),
              ShellIcon(
                Icons.chevron_right_rounded,
                size: look.chevron,
                color: colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
