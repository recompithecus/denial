import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../launcher/app_menu_actions.dart';
import '../launcher/app_menu_style.dart';
import '../launcher/home_app_menu_geometry.dart';
import '../launcher/widgets/app_menu_panel.dart';

/// The menu for [app] (null for an app with no desktop entry) over the
/// catalog, opened by a right click or a hold at [position]: the desk
/// launcher's at pointer size, the drawer's at [AppMenuMetrics.phone].
/// [onAddToHome] adds an Add to home row. Hiding and uninstalling report
/// to [undo].
Future<void> showDesktopAppMenu(
  WidgetRef ref, {
  required DesktopApp? app,
  required String name,
  required Offset position,
  required ValueNotifier<AppUndo?> undo,
  required VoidCallback onDismissLauncher,
  AppMenuMetrics metrics = AppMenuMetrics.desk,
  VoidCallback? onAddToHome,
}) async {
  final details = await loadAppMenuDetails(ref, app);
  final options = appMenuOptions(
    app: app,
    details: details,
    canAddToHome: onAddToHome != null,
  );
  ref
      .read(shellPopupControllerProvider.notifier)
      .show(
        keyName: 'desktop-app-menu',
        debugLabel: 'Desktop app menu',
        pointerPolicy: ShellPointerPolicy.fullScene,
        keyboardPolicy: ShellKeyboardPolicy.capture,
        dismissPolicy: ShellDismissPolicy.outsideTapAndEscape,
        // The menu grows from the pointer itself.
        transitionDuration: Duration.zero,
        barrierColor: const Color(0x00000000),
        builder: (_, handle) => _DesktopAppMenu(
          ref: ref,
          app: app,
          name: name,
          details: details,
          options: options,
          position: position,
          undo: undo,
          metrics: metrics,
          onClose: handle.close,
          onDismissLauncher: onDismissLauncher,
          onAddToHome: onAddToHome,
        ),
      );
}

/// Its actions run on the launcher's [ref]: they finish after the menu has
/// gone.
class _DesktopAppMenu extends StatefulWidget {
  const _DesktopAppMenu({
    required this.ref,
    required this.app,
    required this.name,
    required this.details,
    required this.options,
    required this.position,
    required this.undo,
    required this.metrics,
    required this.onClose,
    required this.onDismissLauncher,
    required this.onAddToHome,
  });

  final WidgetRef ref;
  final DesktopApp? app;
  final String name;
  final DesktopAppDetails details;
  final List<AppMenuOption> options;
  final Offset position;
  final ValueNotifier<AppUndo?> undo;
  final AppMenuMetrics metrics;
  final VoidCallback onClose;
  final VoidCallback onDismissLauncher;
  final VoidCallback? onAddToHome;

  @override
  State<_DesktopAppMenu> createState() => _DesktopAppMenuState();
}

class _DesktopAppMenuState extends State<_DesktopAppMenu> {
  bool _armed = false;
  int? _focused;
  final _focus = FocusNode(debugLabel: 'desktop-app-menu');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  WidgetRef get ref => widget.ref;

  void _choose(AppMenuOption option) {
    final app = widget.app;
    switch (option.kind) {
      case AppMenuOptionKind.shortcut:
        widget.onClose();
        widget.onDismissLauncher();
        if (app != null) {
          unawaited(
            ref.read(appLauncherProvider).launchAction(app, option.action!),
          );
        }
      case AppMenuOptionKind.info:
        widget.onClose();
        widget.onDismissLauncher();
        openAppInfo(ref, widget.details);
      case AppMenuOptionKind.store || AppMenuOptionKind.website:
        widget.onClose();
        widget.onDismissLauncher();
        openStorePage(ref, widget.details);
      case AppMenuOptionKind.removeFromFolder ||
          AppMenuOptionKind.removeFromHome:
        // Rows of home's own menu.
        widget.onClose();
      case AppMenuOptionKind.addToHome:
        widget.onClose();
        widget.onAddToHome?.call();
      case AppMenuOptionKind.hide:
        widget.onClose();
        if (app != null) unawaited(_hide(app));
      case AppMenuOptionKind.uninstall when !_armed:
        setState(() => _armed = true);
      case AppMenuOptionKind.uninstall:
        widget.onClose();
        unawaited(_uninstall());
    }
  }

  Future<void> _hide(DesktopApp app) async {
    final l10n = context.l10n;
    final undo = widget.undo;
    final hidden = await hideApp(ref, app);
    if (hidden == null) {
      undo.value = AppUndo(l10n.homeAppMenuHideFailed(widget.name));
      return;
    }
    undo.value = AppUndo(
      l10n.homeAppMenuHidden(widget.name),
      onUndo: () => unawaited(showAppAgain(ref, hidden)),
    );
  }

  Future<void> _uninstall() async {
    final installer = widget.details.installer;
    if (installer == null) return;
    final l10n = context.l10n;
    final undo = widget.undo;
    undo.value = AppUndo(l10n.homeAppMenuUninstalling(widget.name));
    final failure = await uninstallApp(ref, installer);
    if (failure != null) debugPrint('App menu: $failure');
    undo.value = AppUndo(
      failure == null
          ? l10n.homeAppMenuUninstalled(widget.name)
          : l10n.homeAppMenuUninstallFailed(widget.name),
    );
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final count = widget.options.length;
    final focused = _focused;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        setState(() => _focused = focused == null ? 0 : (focused + 1) % count);
      case LogicalKeyboardKey.arrowUp:
        setState(
          () => _focused = focused == null
              ? count - 1
              : (focused - 1 + count) % count,
        );
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.space
          when focused != null:
        _choose(widget.options[focused]);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final size = AppMenuPanel.sizeOf(context, widget.options, metrics);
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    final rect = placePointerMenu(
      widget.position - origin,
      size,
      MediaQuery.sizeOf(context),
    );
    final shape = BorderRadius.circular(theme.scaledRadius(metrics.baseRadius));
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        Positioned.fromRect(
          rect: rect,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: reduced ? 1 : 0, end: 1),
            duration: AppMenuStyle.handOff,
            curve: Motion.md3EmphasizedDecelerate,
            builder: (context, shown, child) => Opacity(
              opacity: shown,
              child: Transform.scale(
                scale:
                    AppMenuStyle.handOffScale +
                    (1 - AppMenuStyle.handOffScale) * shown,
                alignment: Alignment.topLeft,
                child: child,
              ),
            ),
            child: Focus(
              focusNode: _focus,
              autofocus: true,
              onKeyEvent: _key,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                label: context.l10n.homeAppMenuSemantics(widget.name),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: shape,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        theme.panelColor(colors.panelBackground),
                        theme.panelColor(colors.panelBackgroundBottom),
                      ],
                    ),
                    border: Border.all(color: colors.hairline),
                    boxShadow: metrics.shadow,
                  ),
                  child: ClipRRect(
                    borderRadius: shape,
                    child: AppMenuPanel(
                      options: widget.options,
                      metrics: metrics,
                      appIconPath: widget.app?.iconPath,
                      armed: _armed,
                      focused: _focused,
                      onFocus: (index) => setState(() => _focused = index),
                      onChoose: _choose,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
