import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../../state/reference_shell_metrics.dart';
import '../app_menu_actions.dart';
import '../app_menu_style.dart';
import '../home_app_menu_controller.dart';
import '../home_app_menu_geometry.dart';
import '../home_grid_geometry.dart';
import 'app_menu_panel.dart';

/// The popup layer of a held app's menu: the menu grows out of the lifted
/// icon, and the layer takes the presses around it. Home draws the dim and
/// the lifted icon itself, beneath this layer, so the icon a drag takes is
/// the one already shown.
class HomeAppMenuLayer extends StatefulWidget {
  const HomeAppMenuLayer({super.key, required this.controller});

  final HomeAppMenuController controller;

  @override
  State<HomeAppMenuLayer> createState() => _HomeAppMenuLayerState();
}

class _HomeAppMenuLayerState extends State<HomeAppMenuLayer>
    with TickerProviderStateMixin {
  /// 0 at the icon, 1 open; a spring, so it may pass 1 a little.
  late final _open = AnimationController.unbounded(vsync: this);

  /// 1 shown, 0 handed off to a drag.
  late final _fade = AnimationController(
    vsync: this,
    value: 1,
    duration: AppMenuStyle.handOff,
  );
  HomeAppMenuPhase? _phase;
  bool _opened = false;
  final _focus = FocusNode(debugLabel: 'home-app-menu');

  HomeAppMenuController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.menu.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _changed();
    });
  }

  @override
  void dispose() {
    _controller.menu.removeListener(_changed);
    _open.dispose();
    _fade.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  void _changed() {
    if (!mounted) return;
    final menu = _controller.menu.value;
    if (menu == null) return;
    if (!_opened &&
        menu.options != null &&
        menu.phase == HomeAppMenuPhase.open) {
      _opened = true;
      _spring(1);
    }
    if (menu.phase != _phase) {
      _phase = menu.phase;
      switch (menu.phase) {
        case HomeAppMenuPhase.open:
          break;
        case HomeAppMenuPhase.handOff:
          _open.stop();
          _fade
              .animateBack(
                0,
                duration: _reduced ? Duration.zero : AppMenuStyle.handOff,
                curve: Motion.md3EmphasizedAccelerate,
              )
              .whenCompleteOrCancel(_controller.gone);
        case HomeAppMenuPhase.closing:
          if (!_opened || _open.value <= 0.001) {
            _controller.gone();
          } else {
            _spring(0).whenCompleteOrCancel(_controller.gone);
          }
      }
    }
    setState(() {});
  }

  TickerFuture _spring(double target) {
    if (_reduced) {
      _open.value = target;
      return TickerFuture.complete();
    }
    return springTo(
      _open,
      target,
      spring: Motion.snappy,
      telemetryLabel: 'home-app-menu',
    );
  }

  /// Global coordinates in this layer's.
  Rect _local(Rect global) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return global;
    return global.shift(-box.localToGlobal(Offset.zero));
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _controller.close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final menu = _controller.menu.value;
    if (menu == null) return const SizedBox.shrink();
    final interactive = menu.phase == HomeAppMenuPhase.open;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: IgnorePointer(
        ignoring: !interactive,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _controller.outside(),
            ),
            if (menu.options case final options?)
              AnimatedBuilder(
                animation: Listenable.merge([_open, _fade]),
                builder: (context, _) => _menu(context, menu, options),
              ),
            Positioned.fromRect(
              rect: _local(menu.liftedRect).inflate(6),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) => _controller.iconDown(event.position),
                onPointerMove: (event) => _controller.iconMove(event.position),
                onPointerUp: (event) => _controller.iconUp(event.position),
                onPointerCancel: (event) =>
                    _controller.iconUp(event.position, cancelled: true),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu(
    BuildContext context,
    HomeAppMenu menu,
    List<AppMenuOption> options,
  ) {
    const metrics = AppMenuMetrics.phone;
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final size = AppMenuPanel.sizeOf(context, options, metrics);
    final padding = MediaQuery.paddingOf(context);
    final icon = _local(menu.liftedRect);
    final place = placeAppMenu(
      icon: icon,
      tile: _local(menu.faceRect),
      size: size,
      bounds: AppMenuBounds(
        screen: MediaQuery.sizeOf(context),
        top: padding.top + ReferenceShellMetrics.statusBarHeight + 8,
        bottom: padding.bottom + 12,
      ),
    );
    final progress = _open.value;
    final shell = Rect.lerp(icon, place.rect, math.max(0, progress))!;
    final radius = _lerp(
      icon.width * HomeTileMetrics.iconRadiusFraction,
      theme.scaledRadius(metrics.baseRadius),
      progress.clamp(0.0, 1.0),
    );
    final fade = _fade.value;
    final content = Curves.easeOut.transform(
      interval(progress, AppMenuStyle.contentFrom, 1),
    );
    final scale = _lerp(AppMenuStyle.handOffScale, 1, fade);
    final scrolls = size.height > place.rect.height + 0.5;
    final shape = BorderRadius.circular(radius);
    return Positioned.fromRect(
      rect: shell,
      child: Opacity(
        opacity: (fade * math.min(1, math.max(0, progress) * 3)).clamp(0, 1),
        child: Transform.scale(
          scale: scale,
          origin: icon.center - shell.center,
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: context.l10n.homeAppMenuSemantics(menu.item.app?.name ?? ''),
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
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: place.rect.width,
                  maxWidth: place.rect.width,
                  minHeight: place.rect.height,
                  maxHeight: place.rect.height,
                  child: Transform.translate(
                    offset: place.rect.topLeft - shell.topLeft,
                    child: Opacity(
                      opacity: content,
                      child: SingleChildScrollView(
                        physics: scrolls
                            ? null
                            : const NeverScrollableScrollPhysics(),
                        child: AppMenuPanel(
                          options: options,
                          metrics: metrics,
                          appIconPath: menu.item.app?.iconPath,
                          armed: menu.armed,
                          onChoose: _controller.choose,
                        ),
                      ),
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

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Dims home behind a held app and its menu; the lifted icon stays above.
class HomeAppMenuScrim extends StatelessWidget {
  const HomeAppMenuScrim({super.key, required this.dimmed});

  final ValueListenable<bool> dimmed;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<bool>(
        valueListenable: dimmed,
        builder: (context, dim, _) => AnimatedOpacity(
          opacity: dim ? 1 : 0,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMenuStyle.dim,
          child: const ColoredBox(
            color: Color.fromRGBO(0, 0, 0, AppMenuStyle.dimAlpha),
          ),
        ),
      ),
    );
  }
}
