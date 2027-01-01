import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show hapticsServiceProvider;
import 'package:denial_flutter_sdk/tokens.dart';

import '../app_menu_actions.dart';
import '../app_menu_style.dart';
import '../home_drag_controller.dart';
import '../home_grid_geometry.dart';
import '../home_interactions.dart';
import 'home_frost.dart';
import 'launcher_icon.dart';

/// What a hold on an app's icon shows: the app's own shortcuts, then App
/// info and a way off home or out of its folder, in a glass island that
/// grows out of the lifted icon, above it (below its name when there is no
/// room above), over home dimmed beneath.
///
/// A row runs its shortcut or does what it says; Uninstall, for an app its
/// installer can remove, asks for a second tap. A press anywhere else puts
/// the app back, and does nothing more. The finger moving on from the hold
/// carries the app off: the menu fades and the drag goes on as any other.
class HomeAppMenuLayer extends ConsumerStatefulWidget {
  const HomeAppMenuLayer({super.key});

  /// The shortcuts [item]'s menu lists.
  static List<DesktopAppAction> actionsOf(HomeGridItem item) =>
      item.isApp && !item.resizable
      ? item.app?.actions ?? const <DesktopAppAction>[]
      : const <DesktopAppAction>[];

  /// The rows under the shortcuts: App info for an installed app, then
  /// out of its folder, or off home while the drawer keeps it, then
  /// Uninstall when [details] name an installer that can remove it.
  static List<_Row> _rowsOf(
    HomeGridItem item, {
    required bool inFolder,
    required bool drawer,
    DesktopAppDetails details = DesktopAppDetails.none,
  }) {
    if (!item.isApp || item.resizable) return const [];
    return [
      if (item.app != null) _Row.appInfo,
      if (details.storePage case final page?)
        page is WebsiteLink ? _Row.website : _Row.store,
      if (inFolder) _Row.removeFromFolder else if (drawer) _Row.removeFromHome,
      if (item.app != null) _Row.hide,
      if (item.app != null && details.installer != null) _Row.uninstall,
    ];
  }

  /// Whether a hold on [item] opens its menu.
  static bool hasMenu(
    HomeGridItem item, {
    required bool inFolder,
    required bool drawer,
  }) =>
      actionsOf(item).isNotEmpty ||
      _rowsOf(item, inFolder: inFolder, drawer: drawer).isNotEmpty;

  @override
  ConsumerState<HomeAppMenuLayer> createState() => _HomeAppMenuLayerState();
}

enum _Row {
  appInfo,
  store,
  website,
  removeFromFolder,
  removeFromHome,
  hide,
  uninstall,
}

class _HomeAppMenuLayerState extends ConsumerState<HomeAppMenuLayer>
    with TickerProviderStateMixin {
  /// The theme's hold menu, checked, read again whenever the theme changes.
  ShellHoldMenuTokens _look = ShellHomeTokens.denial.holdMenu;
  double get _width => _look.width;
  double get _rowHeight => _look.row;
  double get _dividerHeight => _look.divider;
  double get _padding => _look.padding;
  double get _iconGap => _look.iconGap;
  double get _margin => _look.margin;
  double get _radius => _look.radius;

  /// Home dims by 28 % beneath the menu.
  Color get _dim => _look.dim;

  /// Handing the app to a drag, the menu gives way this quickly.
  Duration get _handOff => _look.handOff;
  Duration get _fold => _look.fold;

  late final _open = MotionController(
    vsync: this,
    duration: Motion.scaled(_look.open),
  );

  /// The rows appear inside the island as it grows.
  late final _content = _open.drive(
    CurveTween(curve: const Interval(0.55, 1, curve: Curves.easeOut)),
  );
  late final _fade = MotionController(
    vsync: this,
    duration: Motion.scaled(_handOff),
    value: 1,
  );
  late final _dimming = AnimationMin<double>(_open, _fade);

  late HomeInteractions _interactions;
  bool _attached = false;
  bool _reduceMotion = false;

  /// The held app the menu shows, kept while the menu leaves.
  HomeDrag? _shown;
  bool _leaving = false;

  /// A row is running: the menu gives way at once, as when carried.
  bool _chosen = false;

  /// The shown app's installer, once its entry is read.
  DesktopAppDetails _details = DesktopAppDetails.none;

  /// Uninstall was tapped once: the next tap removes the app.
  bool _armed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    final look = context.checkedTheme.tokens.home.holdMenu;
    if (!identical(look, _look)) {
      _look = look;
      _open.duration = Motion.scaled(look.open);
      _fade.duration = Motion.scaled(look.handOff);
    }
    // Home hidden under an app: a menu on its way out is gone now, not
    // when home shows again. The build that follows draws nothing.
    if (_leaving && !TickerMode.valuesOf(context).enabled) {
      _shown = null;
      _leaving = false;
      _open
        ..stop()
        ..value = 0;
      _fade
        ..stop()
        ..value = 1;
    }
    final interactions = HomeInteractionScope.of(context);
    if (_attached && identical(interactions, _interactions)) return;
    if (_attached) _interactions.drag.drag.removeListener(_dragChanged);
    _interactions = interactions;
    _attached = true;
    _interactions.drag.drag.addListener(_dragChanged);
    _dragChanged();
  }

  @override
  void dispose() {
    _interactions.drag.drag.removeListener(_dragChanged);
    _open.dispose();
    _fade.dispose();
    super.dispose();
  }

  void _dragChanged() {
    final drag = _interactions.drag.drag.value;
    final shown = _shown;
    final opens =
        drag != null &&
        drag.held &&
        drag.landing == null &&
        HomeAppMenuLayer.hasMenu(
          drag.item,
          inFolder: drag.inFolder,
          drawer: _interactions.drawerEnabled,
        );
    if (opens) {
      if (shown == null || shown.item.id != drag.item.id || _leaving) {
        _leaving = false;
        _fade.value = 1;
        setState(() {
          _shown = drag;
          _details = DesktopAppDetails.none;
          _armed = false;
        });
        unawaited(_loadDetails(drag.item));
        ref.read(hapticsServiceProvider).tick();
        if (_reduceMotion) {
          _open.value = 1;
        } else {
          _open.value = 0;
          springTo(
            _open,
            1,
            spring: Motion.snappy,
            telemetryLabel: 'home_app_menu_open',
          );
        }
      } else if (!identical(shown, drag)) {
        setState(() => _shown = drag);
      }
      return;
    }
    if (shown == null || _leaving) return;
    setState(() => _leaving = true);
    final carried =
        drag != null &&
        drag.item.id == shown.item.id &&
        drag.landing == null &&
        !drag.held;
    if (_reduceMotion) {
      _hide();
    } else if (carried || _chosen) {
      // The finger carries the app on, or a row runs: the menu gives way
      // at once.
      _fade
          .animateTo(
            0,
            duration: Motion.scaled(_handOff),
            curve: Curves.easeOut,
          )
          .whenComplete(_hide);
    } else {
      // Put back, or opened: the menu folds into the icon.
      _open
          .animateBack(
            0,
            duration: _fold,
            curve: Motion.md3EmphasizedAccelerate,
          )
          .whenComplete(_hide);
    }
  }

  Future<void> _loadDetails(HomeGridItem item) async {
    final details = await loadAppMenuDetails(ref, item.app);
    if (!mounted || _shown?.item.id != item.id || _leaving) return;
    if (details.installer != null || details.storePage != null) {
      setState(() => _details = details);
    }
  }

  Future<void> _uninstall(
    HomeGridItem item,
    DesktopAppInstaller installer,
  ) async {
    final l10n = context.l10n;
    final undo = ref.read(appUndoProvider);
    final name = item.app?.name ?? item.id;
    undo.value = AppUndo(l10n.homeAppMenuUninstalling(name));
    final failure = await uninstallApp(ref, installer);
    if (failure != null) debugPrint('App menu: $failure');
    undo.value = AppUndo(
      failure == null
          ? l10n.homeAppMenuUninstalled(name)
          : l10n.homeAppMenuUninstallFailed(name),
    );
  }

  /// Hides the app everywhere; Undo shows it again where home had it.
  Future<void> _hideApp(DesktopApp app) async {
    final l10n = context.l10n;
    final undo = ref.read(appUndoProvider);
    final hidden = await hideApp(ref, app);
    undo.value = hidden == null
        ? AppUndo(l10n.homeAppMenuHideFailed(app.name))
        : AppUndo(
            l10n.homeAppMenuHidden(app.name),
            onUndo: () => unawaited(showAppAgain(ref, hidden)),
          );
  }

  void _hide() {
    if (!mounted || !_leaving) return;
    setState(() {
      _shown = null;
      _leaving = false;
    });
    _open.value = 0;
    _fade.value = 1;
  }

  /// A press outside the island once the hold has ended: on the lifted icon
  /// it takes the app again, anywhere else it puts the app back.
  void _pressOutside(PointerDownEvent event) {
    final drag = _interactions.drag.drag.value;
    if (drag == null || !drag.held || !drag.resting) return;
    if (HomeDragController.heldIconRect(drag).contains(event.position)) {
      return;
    }
    _interactions.dismissAppMenu(event.pointer);
  }

  void _run(DesktopAppAction action) {
    final shown = _shown;
    if (shown == null || _leaving) return;
    ref.read(hapticsServiceProvider).pulse();
    _chosen = true;
    _interactions.launchAction(shown.item, action);
    _chosen = false;
  }

  void _choose(_Row row) {
    final shown = _shown;
    if (shown == null || _leaving) return;
    if (row == _Row.uninstall && !_armed) {
      ref.read(hapticsServiceProvider).tick();
      setState(() => _armed = true);
      return;
    }
    ref.read(hapticsServiceProvider).pulse();
    _chosen = true;
    switch (row) {
      case _Row.appInfo:
        _interactions.openAppInfo(shown.item);
      case _Row.removeFromFolder:
        _interactions.removeFromFolder(shown.item);
      case _Row.removeFromHome:
        _interactions.removeFromHome(shown.item);
      case _Row.store || _Row.website:
        final details = _details;
        _interactions.drag.abandon();
        openStorePage(ref, details);
      case _Row.hide:
        final app = shown.item.app;
        _interactions.drag.abandon();
        if (app != null) unawaited(_hideApp(app));
      case _Row.uninstall:
        final installer = _details.installer;
        _interactions.drag.abandon();
        if (installer != null) unawaited(_uninstall(shown.item, installer));
    }
    _chosen = false;
  }

  /// Where the island goes: centered on the icon and above it, or below
  /// the app's name when there is more room there. It never leaves the
  /// screen and never covers the icon; rows that do not fit scroll.
  Rect _place(Size size, Rect icon, Rect tile, double content) {
    final padding = MediaQuery.paddingOf(context);
    final width = math.min(_width, size.width - _margin * 2);
    final wanted = content + _padding * 2;
    final lifted = icon.inflate(icon.width * 0.06);
    final topLimit = padding.top + _margin;
    final bottomLimit = size.height - padding.bottom - _margin;
    final roomAbove = lifted.top - _iconGap - topLimit;
    // The cell is taller than what it draws: below means below the name's
    // two lines.
    final name =
        tile.top +
        HomeTileMetrics.iconBox +
        HomeTileMetrics.labelGap +
        HomeTileMetrics.label;
    final belowTop = math.max(lifted.bottom, name) + _iconGap;
    final roomBelow = bottomLimit - belowTop;
    final above = roomAbove >= wanted || roomAbove >= roomBelow;
    final height = math.min(
      wanted,
      math.max(_rowHeight + _padding * 2, above ? roomAbove : roomBelow),
    );
    final top = above ? lifted.top - _iconGap - height : belowTop;
    final left = (icon.center.dx - width / 2)
        .clamp(_margin, math.max(_margin, size.width - _margin - width))
        .toDouble();
    return Rect.fromLTWH(left, top, width, height);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) return const SizedBox.shrink();
    final actions = HomeAppMenuLayer.actionsOf(shown.item);
    final rows = HomeAppMenuLayer._rowsOf(
      shown.item,
      inFolder: shown.inFolder,
      drawer: _interactions.drawerEnabled,
      details: _details,
    );
    if (actions.isEmpty && rows.isEmpty) return const SizedBox.shrink();
    final divided = actions.isNotEmpty && rows.isNotEmpty;
    final content =
        (actions.length + rows.length) * _rowHeight +
        (divided ? _dividerHeight : 0);
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.attached && box.hasSize
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    final iconGlobal = HomeDragController.visualRectFor(shown, shown.anchor);
    final icon = iconGlobal.shift(-origin);
    final tile = (shown.anchor - shown.grip - origin) & shown.size;
    final theme = context.checkedTheme;
    final colors = theme.colors;
    final radius = theme.scaledRadius(_radius);
    final shape = BorderRadius.circular(radius);
    return ShellCheckedControls(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final menu = _place(constraints.biggest, icon, tile, content);
          final scrolls = menu.height < content + _padding * 2;
          return Stack(
            fit: StackFit.expand,
            children: [
              // Home dims beneath; a press here puts the app back.
              IgnorePointer(
                ignoring: _leaving,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _pressOutside,
                  child: FadeTransition(
                    opacity: _dimming,
                    child: ColoredBox(color: _dim),
                  ),
                ),
              ),
              // One island: frost, shadow and rows grow out of the icon
              // together, the rows revealed inside it.
              FadeTransition(
                opacity: _fade,
                child: RetainedWindowMotion(
                  progress: _open,
                  begin: iconGlobal,
                  beginIsGlobal: true,
                  end: menu,
                  beginRadius:
                      iconGlobal.width * HomeTileMetrics.iconRadiusFraction,
                  endRadius: radius,
                  transformChild: false,
                  shadows: _look.shadow == ShellHoldMenuTokens.denialShadow
                      ? context.floatingShadow(own: [_look.shadow])
                      : [_look.shadow],
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      HomeFrost(
                        overlay: theme.panelColor(colors.panelBackground),
                      ),
                      Positioned.fromRect(
                        rect: menu,
                        child: IgnorePointer(
                          ignoring: _leaving,
                          child: FadeTransition(
                            opacity: _content,
                            child: RepaintBoundary(
                              child: _Island(
                                shape: shape,
                                padding: _padding,
                                scrolls: scrolls,
                                children: [
                                  for (final action in actions)
                                    _MenuRow(
                                      label: action.name,
                                      icon: action.iconPath == null
                                          ? LauncherIcon.of(shown.item)
                                          : AppIconImage(
                                              iconPath: action.iconPath,
                                            ),
                                      height: _rowHeight,
                                      onTap: () => _run(action),
                                    ),
                                  if (divided)
                                    Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: _look.rowInset,
                                        vertical: (_dividerHeight - 1) / 2,
                                      ),
                                      child: SizedBox(
                                        height: 1,
                                        child: ColoredBox(
                                          color: colors.hairline,
                                        ),
                                      ),
                                    ),
                                  for (final row in rows) _menuRow(row),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// One of the shell's rows under the app's shortcuts.
  Widget _menuRow(_Row row) {
    final l10n = context.l10n;
    final theme = context.checkedTheme;
    final glyph = switch (row) {
      _Row.appInfo => Icons.info_outline_rounded,
      _Row.removeFromFolder => Icons.folder_off_rounded,
      _Row.removeFromHome => Icons.remove_circle_outline_rounded,
      _Row.store => Icons.storefront_outlined,
      _Row.website => Icons.open_in_new,
      _Row.hide => Icons.visibility_off_outlined,
      _Row.uninstall => Icons.delete_outline_rounded,
    };
    final ink = row == _Row.uninstall && _armed
        // At rest, and under a finger.
        ? theme.fadedInk(AppMenuStyle.destructive, 1, [
            theme.colors.panelBackground.withValues(alpha: 1),
            Color.alphaBlend(
              _MenuRow.pressed(theme),
              theme.colors.panelBackground.withValues(alpha: 1),
            ),
          ])
        : theme.colors.panelText;
    // What removes something at the first tap, or asks for the second.
    final removes =
        row == _Row.removeFromFolder ||
        row == _Row.removeFromHome ||
        row == _Row.uninstall;
    final shown = _MenuRow(
      label: switch (row) {
        _Row.appInfo => l10n.homeAppMenuAppInfo,
        _Row.removeFromFolder => l10n.homeAppMenuRemoveFromFolder,
        _Row.removeFromHome => l10n.homeAppMenuRemoveFromHome,
        _Row.store => l10n.homeAppMenuOpenInStore,
        _Row.website => l10n.homeAppMenuOpenWebsite,
        _Row.hide => l10n.homeAppMenuHide,
        _Row.uninstall when _armed => l10n.homeAppMenuTapToUninstall,
        _Row.uninstall => l10n.homeAppMenuUninstall,
      },
      icon: removes
          ? ShellBuiltInIcon(glyph, size: _look.glyph, color: ink)
          : ShellIcon(glyph, size: _look.glyph, color: ink),
      height: _rowHeight,
      onTap: () => _choose(row),
    );
    // "Tap to uninstall" is a question: no font of a theme's asks it.
    return row == _Row.uninstall ? ShellTrustedControls(child: shown) : shown;
  }
}

/// The menu's rows inside its hairline, on the frost drawn beneath.
class _Island extends StatelessWidget {
  const _Island({
    required this.shape,
    required this.padding,
    required this.scrolls,
    required this.children,
  });

  final BorderRadius shape;

  /// The rows to the island's edge, all sides.
  final double padding;
  final bool scrolls;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = Column(mainAxisSize: MainAxisSize.min, children: children);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: context.floatingBorder,
        ),
        // Taps between the rows stay on the island.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: ClipRRect(
            borderRadius: shape,
            child: Padding(
              padding: EdgeInsets.all(padding),
              child: scrolls
                  ? SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: rows,
                    )
                  : rows,
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of the menu: a shortcut, with its icon or the app's, or one of
/// the rows under them.
class _MenuRow extends StatefulWidget {
  const _MenuRow({
    required this.label,
    required this.icon,
    required this.height,
    required this.onTap,
  });

  final String label;
  final Widget icon;
  final double height;
  final VoidCallback onTap;

  /// Ink over a pressed row, no stronger than its words can be read on.
  static Color pressed(ShellThemeData theme) => theme.tintUnder(
    theme.colors.panelText.withValues(alpha: theme.tokens.home.holdMenu.press),
    [theme.colors.panelText],
    theme.colors.panelBackground,
  );

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.checkedTheme;
    final colors = theme.colors;
    final look = theme.tokens.home.holdMenu;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapCancel: () => _press(false),
        onTap: () {
          _press(false);
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: Motion.scaled(look.pressDuration),
          height: widget.height,
          padding: EdgeInsets.symmetric(horizontal: look.rowInset),
          decoration: theme.highlightFill(
            ShellDensity.of(context),
            // Controls inside an island take the foreground at 8 %.
            color: _pressed
                ? _MenuRow.pressed(theme)
                : colors.panelText.withValues(alpha: 0),
            radius: theme.scaledRadius(look.rowRadius),
          ),
          child: Row(
            children: [
              SizedBox.square(dimension: look.rowIcon, child: widget.icon),
              SizedBox(width: look.rowInset),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ShellText.base
                      .merge(look.rowText)
                      .copyWith(color: colors.panelText),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
