import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../app_menu_actions.dart';
import '../app_menu_style.dart';
import 'launcher_icon.dart';

/// An app menu's rows: the app's shortcuts, a hairline, then the system's
/// options. Rows have fixed heights, so the menu's size is known before it
/// is laid out ([AppMenuPanel.sizeOf]) and the menu can be placed first.
class AppMenuPanel extends StatelessWidget {
  const AppMenuPanel({
    super.key,
    required this.options,
    required this.metrics,
    required this.appIconPath,
    required this.onChoose,
    this.armed = false,
    this.focused,
    this.onFocus,
  });

  final List<AppMenuOption> options;
  final AppMenuMetrics metrics;

  /// The app's icon, shown on each of its shortcuts that has none.
  final String? appIconPath;
  final ValueChanged<AppMenuOption> onChoose;

  /// Uninstall was tapped once and waits for the second tap.
  final bool armed;

  /// The row a pointer or the keyboard is on, on a desk.
  final int? focused;
  final ValueChanged<int?>? onFocus;

  /// The label a row shows.
  static String labelOf(
    AppLocalizations l10n,
    AppMenuOption option, {
    required bool armed,
    required AppMenuMetrics metrics,
  }) {
    return switch (option.kind) {
      AppMenuOptionKind.shortcut => option.action!.name,
      AppMenuOptionKind.info => l10n.homeAppMenuAppInfo,
      AppMenuOptionKind.store => l10n.homeAppMenuOpenInStore,
      AppMenuOptionKind.website => l10n.homeAppMenuOpenWebsite,
      AppMenuOptionKind.hide => l10n.homeAppMenuHide,
      AppMenuOptionKind.uninstall when armed =>
        identical(metrics, AppMenuMetrics.desk)
            ? l10n.homeAppMenuClickToUninstall
            : l10n.homeAppMenuTapToUninstall,
      AppMenuOptionKind.uninstall => l10n.homeAppMenuUninstall,
    };
  }

  static TextStyle labelStyle(BuildContext context, AppMenuMetrics metrics) =>
      ShellCheckedControls.textOf(context).copyWith(
        fontSize: metrics.label,
        fontWeight: FontWeight.w500,
        color: context.checkedTheme.colors.textPrimary,
        decoration: TextDecoration.none,
        height: 1.2,
      );

  /// The space above the first row and below the last: the theme's
  /// floating-panel padding.
  static double paddingOf(BuildContext context, AppMenuMetrics metrics) =>
      context.checkedTheme.space(metrics.density).panelPad;

  /// The menu's size: wide enough for its longest label, the armed
  /// Uninstall's included, so arming never resizes it.
  static Size sizeOf(
    BuildContext context,
    List<AppMenuOption> options,
    AppMenuMetrics metrics,
  ) {
    final l10n = context.l10n;
    final style = labelStyle(context, metrics);
    final scaler = MediaQuery.textScalerOf(context);
    var width = metrics.minWidth;
    for (final option in options) {
      for (final armed in option.destructive ? [false, true] : [false]) {
        final painter = TextPainter(
          text: TextSpan(
            text: labelOf(l10n, option, armed: armed, metrics: metrics),
            style: option.kind == AppMenuOptionKind.uninstall
                ? ShellTrustedControls.textOf(context, style)
                : style,
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        width = math.max(
          width,
          metrics.paddingX * 2 +
              metrics.icon +
              metrics.gapX +
              painter.width +
              8,
        );
        painter.dispose();
      }
    }
    final shortcuts = options
        .where((option) => option.kind == AppMenuOptionKind.shortcut)
        .length;
    final height =
        paddingOf(context, metrics) * 2 +
        options.length * metrics.row +
        (shortcuts > 0 && shortcuts < options.length ? metrics.separator : 0);
    // Long words in a theme's large type are cut, not the menu's side.
    final room = MediaQuery.sizeOf(context).width - 16;
    return Size(math.min(width.ceilToDouble(), room), height);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.checkedTheme.colors;
    final children = <Widget>[];
    for (final (index, option) in options.indexed) {
      final previous = index == 0 ? null : options[index - 1];
      if (previous?.kind == AppMenuOptionKind.shortcut &&
          option.kind != AppMenuOptionKind.shortcut) {
        children.add(
          SizedBox(
            height: metrics.separator,
            child: Center(child: Container(height: 1, color: colors.hairline)),
          ),
        );
      }
      final row = _AppMenuRow(
        option: option,
        label: labelOf(
          l10n,
          option,
          armed: armed && option.destructive,
          metrics: metrics,
        ),
        metrics: metrics,
        armed: armed && option.destructive,
        focused: focused == index,
        appIconPath: appIconPath,
        onTap: () => onChoose(option),
        onHover: onFocus == null
            ? null
            : (hovered) => onFocus!(hovered ? index : null),
      );
      // "Tap to uninstall" is a question: no font of a theme's asks it.
      children.add(
        KeyedSubtree(
          key: ValueKey(option),
          child: option.kind == AppMenuOptionKind.uninstall
              ? ShellTrustedControls(child: row)
              : row,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: paddingOf(context, metrics)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _AppMenuRow extends StatefulWidget {
  const _AppMenuRow({
    required this.option,
    required this.label,
    required this.metrics,
    required this.armed,
    required this.focused,
    required this.appIconPath,
    required this.onTap,
    this.onHover,
  });

  final AppMenuOption option;
  final String label;
  final AppMenuMetrics metrics;
  final bool armed;
  final bool focused;
  final String? appIconPath;
  final VoidCallback onTap;
  final ValueChanged<bool>? onHover;

  @override
  State<_AppMenuRow> createState() => _AppMenuRowState();
}

class _AppMenuRowState extends State<_AppMenuRow> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  IconData get _glyph => switch (widget.option.kind) {
    AppMenuOptionKind.info => Icons.info_outline,
    AppMenuOptionKind.store => Icons.storefront_outlined,
    AppMenuOptionKind.website => Icons.open_in_new,
    AppMenuOptionKind.hide => Icons.visibility_off_outlined,
    AppMenuOptionKind.uninstall => Icons.delete_outline,
    AppMenuOptionKind.shortcut => Icons.apps,
  };

  Widget _leading(BuildContext context) {
    final metrics = widget.metrics;
    final action = widget.option.action;
    if (action != null) {
      return SizedBox.square(
        dimension: metrics.icon,
        child: LauncherIcon(iconPath: action.iconPath ?? widget.appIconPath),
      );
    }
    final ink = widget.armed
        ? const Color(0xffffffff)
        : context.checkedTheme.fadedInk(
            context.checkedTheme.colors.textSecondary,
            1,
            _under,
          );
    return SizedBox(
      width: metrics.icon,
      child: widget.option.kind == AppMenuOptionKind.uninstall
          ? ShellBuiltInIcon(_glyph, size: metrics.glyph, color: ink)
          : ShellIcon(_glyph, size: metrics.glyph, color: ink),
    );
  }

  /// What the row's label and glyph lie on: its fill, on either end of the
  /// panel.
  List<Color> _under = const [];

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final ink = context.checkedTheme.colors.panelText;
    final states = context.checkedTheme.tokens.states;
    // In a floating panel a press is lit by the veil, a pointer's focus by
    // the hover ink: there is no tier above the panel to step up to.
    final fill = widget.armed
        ? AppMenuStyle.destructive
        : _pressed
        ? ink.withValues(alpha: states.veil)
        : widget.focused
        ? ink.withValues(alpha: states.hover)
        : ink.withValues(alpha: 0);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMenuStyle.arm;
    final colors = context.checkedTheme.colors;
    _under = [
      for (final end in [colors.panelBackground, colors.panelBackgroundBottom])
        Color.alphaBlend(fill, end.withValues(alpha: 1)),
    ];
    final label = AppMenuPanel.labelStyle(context, metrics);
    final style = label.copyWith(
      color: context.checkedTheme.fadedInk(label.color!, 1, _under),
    );
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        onEnter: widget.onHover == null ? null : (_) => widget.onHover!(true),
        onExit: widget.onHover == null ? null : (_) => widget.onHover!(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _press(true),
          onTapCancel: () => _press(false),
          onTapUp: (_) => _press(false),
          onTap: widget.onTap,
          child: SizedBox(
            height: metrics.row,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: EdgeInsets.all(
                    metrics.highlightInset(context.checkedTheme),
                  ),
                  child: AnimatedContainer(
                    duration: duration,
                    curve: Motion.standard,
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(
                        metrics.highlightRadius(
                          context.checkedTheme,
                          context.checkedTheme.scaledRadius(metrics.baseRadius),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: metrics.paddingX),
                  child: Row(
                    children: [
                      _leading(context),
                      SizedBox(width: metrics.gapX),
                      Expanded(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: widget.armed
                              ? style.copyWith(color: const Color(0xffffffff))
                              : style,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
