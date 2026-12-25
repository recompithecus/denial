import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/workers.dart'
    show BackgroundWorker, serveBackgroundWorker;

import 'dart:async';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:denial_flutter_sdk/rendering.dart';

import 'system_tray_laid_out.dart';

part 'system_tray_icon.dart';
part 'system_tray_menu_session.dart';
part 'system_tray_menu_shape.dart';

typedef SystemTrayInvoke = FutureOr<bool> Function(
  SystemTrayItem item,
  SystemTrayAction action,
  Offset position,
);
typedef SystemTrayMenuLoader = Future<List<SystemTrayMenuEntry>?> Function(
  SystemTrayItem item,
);
typedef SystemTraySubmenuLoader = Future<List<SystemTrayMenuEntry>?> Function(
  SystemTrayItem item,
  int parentId,
);
typedef SystemTrayMenuInvoke = FutureOr<bool> Function(
  SystemTrayItem item,
  int entryId,
);

ValueKey<String> systemTrayItemButtonKey(String id) =>
    ValueKey<String>('system-tray-item:$id');
ValueKey<String> systemTrayItemIconKey(String id) =>
    ValueKey<String>('system-tray-item-icon:$id');
ValueKey<int> systemTrayMenuEntryButtonKey(int id) => ValueKey<int>(id);
ValueKey<String> systemTrayMenuEntryLabelKey(int id) =>
    ValueKey<String>('system-tray-menu-entry-label:$id');
const systemTrayMenuDismissLayerKey = ValueKey<String>(
  'system-tray-menu-dismiss-layer',
);

class SystemTrayModule extends ConsumerWidget {
  const SystemTrayModule({
    required this.horizontal,
    this.wrap = false,
    required this.accent,
    required this.items,
    this.onInvoke,
    this.onLoadMenu,
    this.onLoadSubmenu,
    this.onInvokeMenu,
    super.key,
  });

  final bool horizontal;
  final bool wrap;
  final Color accent;
  final List<SystemTrayItem> items;
  final SystemTrayInvoke? onInvoke;
  final SystemTrayMenuLoader? onLoadMenu;
  final SystemTraySubmenuLoader? onLoadSubmenu;
  final SystemTrayMenuInvoke? onInvokeMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final laidOut = ShellTrayItemScope.maybeOf(context) != null;
    final invoke =
        onInvoke ??
        (item, action, position) => ref
            .read(systemTrayProvider.notifier)
            .invoke(item, action, position);
    final loadMenu =
        onLoadMenu ??
        (item) => ref.read(systemTrayProvider.notifier).loadMenu(item);
    final loadSubmenu =
        onLoadSubmenu ??
        (item, parentId) => ref
            .read(systemTrayProvider.notifier)
            .loadMenu(item, parentId: parentId);
    final invokeMenu =
        onInvokeMenu ??
        (item, entryId) => ref
            .read(systemTrayProvider.notifier)
            .activateMenuEntry(item, entryId);
    final buttons = <Widget>[
      for (var index = 0; index < items.length; index += 1) ...[
        if (index > 0 && !wrap && !laidOut)
          SizedBox(width: horizontal ? 4 : 0, height: horizontal ? 0 : 4),
        _SystemTrayButton(
          key: systemTrayItemButtonKey(items[index].id),
          item: items[index],
          accent: accent,
          onInvoke: invoke,
          onLoadMenu: loadMenu,
          onLoadSubmenu: loadSubmenu,
          onInvokeMenu: invokeMenu,
        ),
      ],
    ];
    return ShellInputRegion(
      debugLabel: 'System tray',
      child: wrap
          ? Wrap(spacing: 8, runSpacing: 8, children: buttons)
          : Flex(
              direction: horizontal ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: laidOut
                  ? CrossAxisAlignment.stretch
                  : CrossAxisAlignment.center,
              children: buttons,
            ),
    );
  }
}

class _SystemTrayButton extends ConsumerStatefulWidget {
  const _SystemTrayButton({
    required this.item,
    required this.accent,
    required this.onInvoke,
    required this.onLoadMenu,
    required this.onLoadSubmenu,
    required this.onInvokeMenu,
    super.key,
  });

  final SystemTrayItem item;
  final Color accent;
  final SystemTrayInvoke onInvoke;
  final SystemTrayMenuLoader onLoadMenu;
  final SystemTraySubmenuLoader onLoadSubmenu;
  final SystemTrayMenuInvoke onInvokeMenu;

  @override
  ConsumerState<_SystemTrayButton> createState() => _SystemTrayButtonState();
}

class _SystemTrayButtonState extends ConsumerState<_SystemTrayButton> {
  final MenuController _menuController = MenuController();
  final Object _menuOwner = Object();
  late final _SystemTrayMenuSessionController _menuSessions;
  Offset? _primaryPosition;
  List<SystemTrayMenuEntry> _menuEntries = const <SystemTrayMenuEntry>[];
  final Map<int, List<SystemTrayMenuEntry>> _submenuEntries =
      <int, List<SystemTrayMenuEntry>>{};
  final Set<int> _loadingSubmenus = <int>{};
  final Set<int> _failedSubmenus = <int>{};
  int _menuGeneration = 0;
  bool _menuOpen = false;

  /// How the surface around the tray lays the item out; null draws Denial's.
  ShellTrayItemScope? _scope;

  /// The output the tray sits on, in scene coordinates, and the part of the
  /// menu overlay it covers. The menu stays inside it, not just inside the
  /// whole canvas, which spans every output.
  Rect? _outputBounds;
  Rect? _menuArea;
  Size _menuOverlaySize = Size.zero;

  @override
  void initState() {
    super.initState();
    _menuSessions = ref.read(_systemTrayMenuSessionProvider.notifier);
  }

  Future<bool> _invoke(SystemTrayAction action, Offset position) async {
    final done = await widget.onInvoke(widget.item, action, position);
    if (done && mounted) _scope?.onActivated?.call();
    return done;
  }

  void _noteMenuOpen(bool open) {
    if (mounted && _scope != null && _menuOpen != open) {
      setState(() => _menuOpen = open);
    }
  }

  Offset _centerPosition() {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      return box.localToGlobal(box.size.center(Offset.zero));
    }
    return Offset.zero;
  }

  Offset _localPosition(Offset globalPosition) {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      return box.globalToLocal(globalPosition);
    }
    return Offset.zero;
  }

  Future<bool> _openFlutterMenu(Offset position) async {
    if (!widget.item.menuAvailable) {
      return false;
    }
    if (_menuController.isOpen) {
      _menuController.close();
      return true;
    }
    final generation = ++_menuGeneration;
    final entries = await widget.onLoadMenu(widget.item);
    if (!mounted || generation != _menuGeneration || entries == null) {
      return false;
    }
    final visibleEntries = entries
        .where((entry) => entry.visible)
        .toList(growable: false);
    if (visibleEntries.isEmpty) {
      return false;
    }
    setState(() {
      _submenuEntries.clear();
      _loadingSubmenus.clear();
      _failedSubmenus.clear();
      _menuEntries = visibleEntries;
      _placeMenuArea();
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || generation != _menuGeneration) {
      return false;
    }
    _menuController.open(
      position: _scope == null ? _localPosition(position) : null,
    );
    return true;
  }

  Future<void> _activatePrimary(Offset position) async {
    if (widget.item.primaryOpensMenu) {
      if (!await _openFlutterMenu(position)) {
        await _invoke(SystemTrayAction.contextMenu, position);
      }
      return;
    }
    if (await _invoke(SystemTrayAction.activate, position)) {
      return;
    }
    if (!await _openFlutterMenu(position) && widget.item.menuAvailable) {
      await _invoke(SystemTrayAction.contextMenu, position);
    }
  }

  Future<void> _openContextMenu(Offset position) async {
    if (!await _openFlutterMenu(position)) {
      await _invoke(SystemTrayAction.contextMenu, position);
    }
  }

  Future<void> _loadSubmenu(int parentId) async {
    if (_loadingSubmenus.contains(parentId)) {
      return;
    }
    final generation = _menuGeneration;
    setState(() {
      _loadingSubmenus.add(parentId);
      _failedSubmenus.remove(parentId);
    });
    List<SystemTrayMenuEntry>? entries;
    try {
      entries = await widget.onLoadSubmenu(widget.item, parentId);
    } on Object {
      entries = null;
    }
    if (!mounted || generation != _menuGeneration) {
      return;
    }
    setState(() {
      _loadingSubmenus.remove(parentId);
      if (entries == null) {
        if (!_submenuEntries.containsKey(parentId)) {
          _failedSubmenus.add(parentId);
        }
        return;
      }
      _failedSubmenus.remove(parentId);
      _submenuEntries[parentId] = List<SystemTrayMenuEntry>.unmodifiable(
        entries.where((entry) => entry.visible),
      );
    });
  }

  /// Full-height strips left and right of [area], then strips above and
  /// below it, as Material splits the screen around them in that order.
  static Iterable<ui.DisplayFeature> _outsideOutput(Rect area, Size overlay) {
    return <Rect>[
          Rect.fromLTRB(0, 0, area.left, overlay.height),
          Rect.fromLTRB(area.right, 0, overlay.width, overlay.height),
          Rect.fromLTRB(area.left, 0, area.right, area.top),
          Rect.fromLTRB(area.left, area.bottom, area.right, overlay.height),
        ]
        .where((strip) => strip.width > 0 && strip.height > 0)
        .map(
          (strip) => ui.DisplayFeature(
            bounds: strip,
            type: ui.DisplayFeatureType.unknown,
            state: ui.DisplayFeatureState.unknown,
          ),
        );
  }

  void _placeMenuArea() {
    _menuArea = null;
    final output = _outputBounds;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (output == null || overlay is! RenderBox || !overlay.hasSize) {
      return;
    }
    final toOverlay = Matrix4.tryInvert(overlay.getTransformTo(null));
    if (toOverlay == null) {
      return;
    }
    final area = MatrixUtils.transformRect(
      toOverlay,
      output,
    ).intersect(Offset.zero & overlay.size);
    if (!area.isEmpty) {
      _menuArea = area;
      _menuOverlaySize = overlay.size;
    }
  }

  Widget _menuInputRegion({required String debugLabel, required Widget child}) {
    return ShellInputRegion(
      debugLabel: debugLabel,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) =>
            _menuSessions.noteMenuPointerDown(event.pointer),
        child: child,
      ),
    );
  }

  List<Widget> _buildMenuChildren(
    BuildContext context,
    List<SystemTrayMenuEntry> entries,
  ) {
    final output = <Widget>[];
    final menuStyle = _menuStyle(context);
    final reservesToggleColumn = entries.any(
      (entry) =>
          entry.visible && entry.toggleType != SystemTrayMenuToggleType.none,
    );
    for (final entry in entries.where((entry) => entry.visible)) {
      if (entry.separator) {
        output.add(
          _menuInputRegion(
            debugLabel: 'System tray menu separator',
            child: _scope == null
                ? Divider(
                    height: 1,
                    thickness: 1,
                    indent: 6,
                    endIndent: 6,
                    color: context.shellColors.hairlineSoft,
                  )
                : Divider(
                    height:
                        context.shellTheme
                                .space(ShellDensity.of(context))
                                .panelPad *
                            2 +
                        1,
                    thickness: 1,
                    color: context.shellColors.hairline,
                  ),
          ),
        );
        continue;
      }
      final children = _buildEntryChildren(context, entry);
      final label = entry.label.isEmpty ? 'Untitled item' : entry.label;
      final leadingIcon = _menuLeadingIcon(
        entry,
        reserveSpace: reservesToggleColumn,
      );
      final style = _menuButtonStyle(context, destructive: entry.destructive);
      final child = Padding(
        key: systemTrayMenuEntryLabelKey(entry.id),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          textHeightBehavior: const TextHeightBehavior(
            applyHeightToFirstAscent: true,
            applyHeightToLastDescent: true,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      );
      if ((entry.hasSubmenu || children.isNotEmpty) && entry.enabled) {
        output.add(
          _menuInputRegion(
            debugLabel: 'System tray submenu entry',
            child: SubmenuButton(
              key: systemTrayMenuEntryButtonKey(entry.id),
              leadingIcon: leadingIcon,
              style: style,
              menuStyle: menuStyle,
              clipBehavior: _menuClip(context),
              useRootOverlay: false,
              hoverOpenDelay: const Duration(milliseconds: 140),
              onOpen: entry.hasSubmenu
                  ? () => unawaited(_loadSubmenu(entry.id))
                  : null,
              menuChildren: children,
              child: child,
            ),
          ),
        );
        continue;
      }
      output.add(
        _menuInputRegion(
          debugLabel: 'System tray menu entry',
          child: MenuItemButton(
            key: systemTrayMenuEntryButtonKey(entry.id),
            leadingIcon: leadingIcon,
            style: style,
            onPressed: entry.enabled && entry.id > 0
                ? () {
                    unawaited(
                      Future<bool>.value(
                        widget.onInvokeMenu(widget.item, entry.id),
                      ),
                    );
                    _scope?.onActivated?.call();
                  }
                : null,
            child: child,
          ),
        ),
      );
    }
    return output;
  }

  List<Widget> _buildEntryChildren(
    BuildContext context,
    SystemTrayMenuEntry entry,
  ) {
    final loaded = _submenuEntries[entry.id];
    if (loaded != null && loaded.isNotEmpty) {
      return _buildMenuChildren(context, loaded);
    }
    if (entry.children.isNotEmpty) {
      return _buildMenuChildren(context, entry.children);
    }
    if (!entry.hasSubmenu) {
      return const <Widget>[];
    }
    final label = loaded != null
        ? 'No menu items'
        : _failedSubmenus.contains(entry.id)
        ? 'Unable to load menu'
        : 'Loading…';
    return <Widget>[
      _menuInputRegion(
        debugLabel: 'System tray submenu status',
        child: MenuItemButton(
          onPressed: null,
          style: _menuButtonStyle(context, destructive: false),
          child: Text(label),
        ),
      ),
    ];
  }

  /// Material clips a menu to its shape, and with it the theme's shadow that
  /// [_TrayMenuShape] paints round it. A menu's rows stay inside it anyway.
  Clip _menuClip(BuildContext context) =>
      context.floatingShadow().isEmpty ? Clip.antiAlias : Clip.none;

  MenuStyle _menuStyle(BuildContext context) {
    final theme = context.shellTheme;
    final density = ShellDensity.of(context);
    final shadows = theme.floatingShadow(density);
    // Material's own shadow until the theme has one, and the accent's line
    // until the theme has a hairline.
    final themed = theme.tokens.elevation;
    final laidOut = _scope != null;
    final space = theme.space(density);
    final viewHeight = _menuArea?.height ?? MediaQuery.sizeOf(context).height;
    return MenuStyle(
      backgroundColor: WidgetStatePropertyAll<Color>(
        laidOut
            ? laidOutTrayGround(theme)
            : theme.veiled(context.shellColors.panelBackgroundBottom),
      ),
      shadowColor: WidgetStatePropertyAll<Color>(context.shellColors.shadow),
      surfaceTintColor: WidgetStatePropertyAll<Color>(
        ShellMediaColors.transparentDark,
      ),
      elevation: WidgetStatePropertyAll<double>(themed.shadow == null ? 14 : 0),
      padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(vertical: laidOut ? space.panelPad : 4),
      ),
      minimumSize: WidgetStatePropertyAll<Size>(Size(164, 0)),
      maximumSize: WidgetStatePropertyAll<Size>(
        Size(320, (viewHeight - 16).clamp(120, 560).toDouble()),
      ),
      side: WidgetStatePropertyAll<BorderSide>(
        themed.hairline == null
            ? BorderSide(color: theme.accentPalette.outline, width: 1)
            : theme.floatingSide(density),
      ),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        _TrayMenuShape(
          borderRadius: laidOut
              ? BorderRadius.circular(theme.baseRadius(density))
              : theme.outerBorderRadius(10),
          shadows: shadows,
        ),
      ),
      visualDensity: VisualDensity.compact,
    );
  }

  ButtonStyle _menuButtonStyle(
    BuildContext context, {
    required bool destructive,
  }) {
    if (_scope != null) {
      final theme = context.shellTheme;
      final density = ShellDensity.of(context);
      return laidOutTrayEntryStyle(
        context,
        destructive: destructive,
        shape: _rowShape(theme, density, radius: theme.baseRadius(density)),
      );
    }
    final accent = ShellTheme.of(context).accentPalette;
    Color fill(Set<WidgetState> states) =>
        states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)
        ? accent.subtle
        : ShellMediaColors.transparentDark;
    Color ink(Set<WidgetState> states, Color own) => context.shellTheme.inkOn(
      own,
      [context.shellColors.panelBackgroundBottom, fill(states)],
    );
    return ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.disabled)) {
          return context.shellColors.textTertiary;
        }
        return ink(
          states,
          destructive
              ? context.shellColors.performanceBad
              : context.shellColors.textPrimary,
        );
      }),
      iconColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.disabled)) {
          return context.shellColors.textTertiary;
        }
        return ink(
          states,
          destructive
              ? context.shellColors.performanceBad
              : context.shellColors.textSecondary,
        );
      }),
      backgroundColor: WidgetStateProperty.resolveWith<Color>(fill),
      overlayColor: WidgetStatePropertyAll<Color>(
        ShellMediaColors.transparentDark,
      ),
      textStyle: WidgetStatePropertyAll<TextStyle>(
        TextStyle(
          fontFamilyFallback: ShellText.fallbackFontFamilies,
          fontSize: 12,
          height: 1.25,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w500,
          decoration: TextDecoration.none,
        ),
      ),
      padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: 10),
      ),
      minimumSize: WidgetStatePropertyAll<Size>(Size(164, 28)),
      maximumSize: WidgetStatePropertyAll<Size>(Size(320, 28)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        _rowShape(context.shellTheme, ShellDensity.of(context)),
      ),
      alignment: AlignmentDirectional.centerStart,
    );
  }

  Widget? _menuLeadingIcon(
    SystemTrayMenuEntry entry, {
    required bool reserveSpace,
  }) {
    if (entry.toggleType == SystemTrayMenuToggleType.none) {
      return reserveSpace ? const SizedBox(width: 16, height: 16) : null;
    }
    if (entry.toggleState < 0) {
      return ShellIcon(Icons.remove, size: 16);
    }
    if (entry.toggleState == 0) {
      return const SizedBox(width: 16, height: 16);
    }
    return ShellIcon(
      entry.toggleType == SystemTrayMenuToggleType.radio
          ? Icons.radio_button_checked
          : Icons.check,
      size: 16,
    );
  }

  @override
  void didUpdateWidget(covariant _SystemTrayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.menuPath != widget.item.menuPath) {
      _menuGeneration += 1;
      _menuEntries = const <SystemTrayMenuEntry>[];
      _submenuEntries.clear();
      _loadingSubmenus.clear();
      _failedSubmenus.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _menuController.close();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final attention = item.status == SystemTrayStatus.needsAttention;
    final passive = item.status == SystemTrayStatus.passive;
    final label = item.title.isNotEmpty
        ? item.title
        : item.iconName.isNotEmpty
        ? item.iconName
        : 'System tray';
    void activate() => unawaited(_activatePrimary(_centerPosition()));
    _outputBounds = ShellInputClip.boundsOf(context);
    final scope = _scope = ShellTrayItemScope.maybeOf(context);
    // A menu keeps to the part of its overlay between display features.
    // Cover all of the overlay outside this output with them. Padding would
    // not reach it: OverlayPortal gives its child the overlay's padding.
    final media = MediaQuery.of(context);
    final area = _menuArea;
    final menuMedia = area == null
        ? media
        : media.copyWith(
            displayFeatures: <ui.DisplayFeature>[
              ...media.displayFeatures,
              ..._outsideOutput(area, _menuOverlaySize),
            ],
          );
    return MediaQuery(
      data: menuMedia,
      child: MenuAnchor(
        controller: _menuController,
        consumeOutsideTap: false,
        useRootOverlay: false,
        clipBehavior: _menuClip(context),
        style: scope == null
            ? _menuStyle(context)
            : _menuStyle(context).copyWith(alignment: scope.menuAlignment),
        alignmentOffset: scope?.menuOffset ?? Offset.zero,
        onOpen: () {
          _menuSessions.show(_menuOwner, _menuController.close);
          _noteMenuOpen(true);
        },
        onClose: () {
          _menuSessions.clear(_menuOwner);
          _noteMenuOpen(false);
        },
        menuChildren: [
          if (scope != null) TrayMenuOwner(title: label),
          ..._buildMenuChildren(context, _menuEntries),
        ],
        child: Semantics(
          button: true,
          label: label,
          value: _statusSemantics(item.status),
          onTap: activate,
          child: ExcludeSemantics(
            child: MouseRegion(
              cursor: ShellMouseCursors.link,
              child: Listener(
                onPointerDown: (event) {
                  if (event.buttons == kMiddleMouseButton) {
                    unawaited(
                      _invoke(
                        SystemTrayAction.secondaryActivate,
                        event.position,
                      ),
                    );
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) =>
                      _primaryPosition = details.globalPosition,
                  onTap: () => unawaited(
                    _activatePrimary(_primaryPosition ?? _centerPosition()),
                  ),
                  onSecondaryTapDown: (details) =>
                      unawaited(_openContextMenu(details.globalPosition)),
                  child: scope == null
                      ? _icon(attention: attention, passive: passive)
                      : LaidOutTrayItem(
                          scope: scope,
                          title: label,
                          icon: _icon(attention: attention, passive: passive),
                          menuOpen: _menuOpen,
                          onActivate: activate,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon({required bool attention, required bool passive}) {
    final item = widget.item;
    final size = _scope?.icon ?? 18;
    return SizedBox.square(
      dimension: size + 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Center(
            child: SizedBox.square(
              key: systemTrayItemIconKey(item.id),
              dimension: size,
              child: Opacity(
                opacity: passive ? 0.52 : 1,
                child: RepaintBoundary(child: _SystemTrayIcon(item: item)),
              ),
            ),
          ),
          if (attention)
            Positioned(
              top: 0,
              right: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.accent,
                  shape: BoxShape.circle,
                ),
                child: const SizedBox.square(dimension: 4),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _menuSessions.clear(_menuOwner);
    super.dispose();
  }
}
