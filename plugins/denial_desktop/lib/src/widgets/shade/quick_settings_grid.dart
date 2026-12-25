part of 'quick_settings_tiles.dart';

class QuickTileDialogGrid extends InheritedWidget {
  const QuickTileDialogGrid({
    required this.geometry,
    required super.child,
    super.key,
  });

  final QuickTileGridGeometry geometry;

  static QuickTileGridGeometry? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<QuickTileDialogGrid>()
      ?.geometry;

  @override
  bool updateShouldNotify(QuickTileDialogGrid oldWidget) =>
      geometry.column != oldWidget.geometry.column ||
      geometry.gutter != oldWidget.geometry.gutter ||
      geometry.capsule != oldWidget.geometry.capsule;
}

/// A single item placed in the mobile quick-settings grid.
class QuickSettingsGridItem {
  const QuickSettingsGridItem({
    required this.id,
    required this.span,
    required this.child,
  });

  final String id;
  final QuickTileSpan span;
  final Widget child;
}

typedef QuickTileMoveCallback = void Function(
  String id, {
  required bool toVisible,
  required int toIndex,
});

/// The grid of quick-settings tiles. Purely presentational in normal mode;
/// in [editing] mode it shows hidden tiles below a thin horizontal separator
/// line and allows long-press dragging any tile to reorder or toggle visibility.
class QuickSettingsTiles extends ConsumerStatefulWidget {
  const QuickSettingsTiles({
    super.key,
    required this.visibleTiles,
    this.hiddenTiles = const <QuickSettingsGridItem>[],
    this.editing = false,
    this.onMoveTile,
    this.scrollController,
    this.expansionProgress,
    this.heightFactor = 1,
  });

  final List<QuickSettingsGridItem> visibleTiles;
  final List<QuickSettingsGridItem> hiddenTiles;
  final bool editing;
  final QuickTileMoveCallback? onMoveTile;
  final ScrollController? scrollController;
  final Animation<double>? expansionProgress;

  /// Taller tiles keep the same text size and gaps between rows.
  final double heightFactor;

  @override
  ConsumerState<QuickSettingsTiles> createState() => _QuickSettingsTilesState();
}

class _QuickSettingsTilesState extends ConsumerState<QuickSettingsTiles>
    with SingleTickerProviderStateMixin {
  static const Duration _dragHoldDuration = Duration(milliseconds: 280);
  static const double _autoScrollEdge = 64.0;
  static const double _autoScrollMaxSpeed = 480.0;

  final GlobalKey _gridKey = GlobalKey(debugLabel: 'quick-settings-tiles-grid');
  late final Ticker _autoScrollTicker = createTicker(_onAutoScrollTick);
  Duration _lastAutoScrollElapsed = Duration.zero;
  double _autoScrollVelocity = 0;

  String? _dragId;
  // The lifted tile overlaps the grid until its drop animation finishes.
  // Its glass must sample the tiles below it, outside their shared frost.
  final _liftedBackdrop = BackdropKey();
  String? _liftedId;
  QuickTileSpan _dragSpan = QuickTileSpan.square;
  Size _dragSize = Size.zero;
  Offset _dragGrabOffset = Offset.zero;
  Offset _dragPointerLocal = Offset.zero;
  Offset _dragGlobalPosition = Offset.zero;

  QuickTileGridGeometry? _geometry;
  double _dividerHeight = 36;
  List<QuickTileGridEntry> _visibleEntries = const <QuickTileGridEntry>[];
  List<QuickTileGridEntry> _hiddenEntries = const <QuickTileGridEntry>[];
  List<({String id, QuickTileSpan span, QuickTileBox box, bool visible})>
  _placed =
      const <
        ({String id, QuickTileSpan span, QuickTileBox box, bool visible})
      >[];

  @override
  void didUpdateWidget(covariant QuickSettingsTiles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editing && !widget.editing) {
      _liftedId = null;
      _endDrag(notify: false);
    }
  }

  @override
  void dispose() {
    _autoScrollTicker.dispose();
    super.dispose();
  }

  void _endDrag({bool notify = true}) {
    _stopAutoScroll();
    if (_dragId == null) return;
    if (notify && mounted) {
      setState(() => _dragId = null);
    } else {
      _dragId = null;
    }
  }

  void _stopAutoScroll() {
    _autoScrollVelocity = 0;
    _lastAutoScrollElapsed = Duration.zero;
    if (_autoScrollTicker.isActive) {
      _autoScrollTicker.stop();
    }
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    if (!widget.editing) return;
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final local = box.globalToLocal(details.globalPosition);
    for (final tile in _placed) {
      if (tile.box.contains(local.dx, local.dy)) {
        ref.read(hapticsServiceProvider).heavyClick();
        setState(() {
          _dragId = tile.id;
          _dragSpan = tile.span;
          _dragSize = Size(tile.box.width, tile.box.height);
          _dragGrabOffset = local - Offset(tile.box.left, tile.box.top);
          _dragPointerLocal = local;
          _dragGlobalPosition = details.globalPosition;
        });
        return;
      }
    }
  }

  void _handleLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_dragId == null || !widget.editing) return;
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    _dragGlobalPosition = details.globalPosition;
    _dragPointerLocal = box.globalToLocal(details.globalPosition);
    _updateDropTarget();
    _syncAutoScroll();
    setState(() {});
  }

  void _handleLongPressEnd(LongPressEndDetails _) => _endDrag();

  void _handleLongPressCancel() => _endDrag();

  void _updateDropTarget() {
    final dragId = _dragId;
    final geometry = _geometry;
    if (dragId == null || geometry == null) return;
    final topLeft = _dragPointerLocal - _dragGrabOffset;
    final centerX = topLeft.dx + _dragSize.width / 2;
    final centerY = topLeft.dy + _dragSize.height / 2;
    final target = findQuickTileDropTarget(
      dragId: dragId,
      dragSpan: _dragSpan,
      centerX: centerX,
      centerY: centerY,
      visibleEntries: _visibleEntries,
      hiddenEntries: _hiddenEntries,
      geometry: geometry,
      dividerHeight: _dividerHeight,
    );
    widget.onMoveTile?.call(
      dragId,
      toVisible: target.visible,
      toIndex: target.index,
    );
  }

  void _syncAutoScroll() {
    final controller = widget.scrollController;
    if (_dragId == null || controller == null || !controller.hasClients) {
      _stopAutoScroll();
      return;
    }
    final scrollable = Scrollable.maybeOf(context);
    final viewportBox = scrollable?.context.findRenderObject() as RenderBox?;
    if (viewportBox == null || !viewportBox.hasSize) {
      _stopAutoScroll();
      return;
    }
    final local = viewportBox.globalToLocal(_dragGlobalPosition);
    final height = viewportBox.size.height;
    double velocity = 0;
    if (local.dy < _autoScrollEdge &&
        controller.offset > controller.position.minScrollExtent) {
      final factor = (1 - local.dy / _autoScrollEdge).clamp(0.0, 1.0);
      velocity = -_autoScrollMaxSpeed * factor;
    } else if (local.dy > height - _autoScrollEdge &&
        controller.offset < controller.position.maxScrollExtent) {
      final factor = (1 - (height - local.dy) / _autoScrollEdge).clamp(
        0.0,
        1.0,
      );
      velocity = _autoScrollMaxSpeed * factor;
    }
    _autoScrollVelocity = velocity;
    if (velocity == 0) {
      _stopAutoScroll();
    } else if (!_autoScrollTicker.isActive) {
      _lastAutoScrollElapsed = Duration.zero;
      _autoScrollTicker.start();
    }
  }

  void _onAutoScrollTick(Duration elapsed) {
    final controller = widget.scrollController;
    if (_dragId == null ||
        _autoScrollVelocity == 0 ||
        controller == null ||
        !controller.hasClients) {
      _stopAutoScroll();
      return;
    }
    final dt = _lastAutoScrollElapsed == Duration.zero
        ? 0.0
        : (elapsed - _lastAutoScrollElapsed).inMicroseconds / 1e6;
    _lastAutoScrollElapsed = elapsed;
    if (dt <= 0) return;
    final position = controller.position;
    final next = (controller.offset + _autoScrollVelocity * dt).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (next == controller.offset) {
      _stopAutoScroll();
      return;
    }
    controller.jumpTo(next);
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _dragPointerLocal = box.globalToLocal(_dragGlobalPosition);
      _updateDropTarget();
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final animDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Motion.cardSettle;
    final theme = ShellTheme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Water runs down the grid with the shade: each row starts filling
        // a little after the one above, and within a row left to right.
        // Closing, the lowest rows drain first, all of it before the
        // shade's blur fades.
        // On a sheet the tiles come down whole with it instead, and their
        // liquid arrives as each one comes into view.
        Widget reveal(Widget child, {required (int, int) cell}) {
          final progress = widget.expansionProgress;
          if (progress == null) return child;
          final (row, column) = cell;
          return liquidPanelReveal(
            context,
            progress: progress,
            start: 0.33 + 0.05 * row + 0.01 * column,
            child: child,
          );
        }

        final width = constraints.maxWidth;
        final geometry = QuickSettingsGridMetrics.forWidth(
          width,
          widget.heightFactor,
        );

        final itemById = <String, QuickSettingsGridItem>{
          for (final item in widget.visibleTiles) item.id: item,
          for (final item in widget.hiddenTiles) item.id: item,
        };
        final visibleEntries = [
          for (final item in widget.visibleTiles)
            QuickTileGridEntry(id: item.id, span: item.span),
        ];
        final visiblePacked = packQuickTileGrid(visibleEntries, geometry);

        if (!widget.editing) {
          _geometry = null;
          _placed = const [];
          if (visiblePacked.tiles.isEmpty) {
            return const SizedBox.shrink();
          }
          return SizedBox(
            height: visiblePacked.totalHeight,
            child: Stack(
              children: [
                for (final placed in visiblePacked.tiles)
                  Positioned(
                    key: ValueKey('qs-tile-${placed.id}'),
                    left: placed.box.left,
                    top: placed.box.top,
                    width: placed.box.width,
                    height: placed.box.height,
                    child: reveal(
                      itemById[placed.id]!.child,
                      cell: (placed.row, placed.column),
                    ),
                  ),
              ],
            ),
          );
        }

        final hiddenEntries = [
          for (final item in widget.hiddenTiles)
            QuickTileGridEntry(id: item.id, span: item.span),
        ];
        final hiddenPacked = packQuickTileGrid(hiddenEntries, geometry);
        final dividerHeight = 36.0 * QuickSettingsGridMetrics.scaleFor(width);
        final visibleSectionHeight = widget.visibleTiles.isEmpty
            ? geometry.row
            : visiblePacked.totalHeight;
        final dividerY = visibleSectionHeight + dividerHeight / 2;
        final hiddenTop = visibleSectionHeight + dividerHeight;
        final hiddenSectionHeight = widget.hiddenTiles.isEmpty
            ? geometry.row
            : hiddenPacked.totalHeight;
        final totalHeight = hiddenTop + hiddenSectionHeight;

        final allPlaced =
            <({String id, QuickTileSpan span, QuickTileBox box, bool visible})>[
              for (final placed in visiblePacked.tiles)
                (
                  id: placed.id,
                  span: placed.span,
                  box: placed.box,
                  visible: true,
                ),
              for (final placed in hiddenPacked.tiles)
                (
                  id: placed.id,
                  span: placed.span,
                  box: placed.box.translateY(hiddenTop),
                  visible: false,
                ),
            ];

        _geometry = geometry;
        _dividerHeight = dividerHeight;
        _visibleEntries = visibleEntries;
        _hiddenEntries = hiddenEntries;
        _placed = allPlaced;

        final gridBackdrop = BackdropGroup.of(context)?.backdropKey;
        if (_dragId != null || animDuration == Duration.zero) {
          _liftedId = _dragId;
        }
        final lifted = allPlaced
            .where((tile) => tile.id == _liftedId)
            .firstOrNull;
        final ordered = [
          for (final tile in allPlaced)
            if (tile.id != _liftedId) tile,
          ?lifted,
        ];

        return RawGestureDetector(
          key: _gridKey,
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            LongPressGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  LongPressGestureRecognizer
                >(
                  () => LongPressGestureRecognizer(
                    duration: _dragHoldDuration,
                    debugOwner: this,
                  ),
                  (recognizer) {
                    recognizer
                      ..onLongPressStart = _handleLongPressStart
                      ..onLongPressMoveUpdate = _handleLongPressMoveUpdate
                      ..onLongPressEnd = _handleLongPressEnd
                      ..onLongPressCancel = _handleLongPressCancel;
                  },
                ),
          },
          child: SizedBox(
            height: totalHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedPositioned(
                  key: const ValueKey('qs-edit-divider'),
                  duration: animDuration,
                  curve: Motion.standard,
                  left: 0,
                  right: 0,
                  top: dividerY - 0.75,
                  height: 1.5,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.shellColors.panelText.withValues(
                          alpha: 0.24,
                        ),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                ),
                if (lifted case final slot? when _dragId != null)
                  AnimatedPositioned(
                    key: const ValueKey('qs-edit-placeholder'),
                    duration: animDuration,
                    curve: Motion.standard,
                    left: slot.box.left,
                    top: slot.box.top,
                    width: slot.box.width,
                    height: slot.box.height,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.shellTheme.focusLine.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(
                            theme.scaledRadius(
                              ShadeReferenceGeometry.cardRadius,
                            ),
                          ),
                          border: Border.all(
                            color: context.shellTheme.focusLine.withValues(
                              alpha: 0.45,
                            ),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final placed in ordered)
                  AnimatedPositioned(
                    key: ValueKey('qs-tile-${placed.id}'),
                    duration: placed.id == _dragId
                        ? Duration.zero
                        : animDuration,
                    curve: Motion.standard,
                    left: placed.id == _dragId
                        ? _dragPointerLocal.dx - _dragGrabOffset.dx
                        : placed.box.left,
                    top: placed.id == _dragId
                        ? _dragPointerLocal.dy - _dragGrabOffset.dy
                        : placed.box.top,
                    width: placed.id == _dragId
                        ? _dragSize.width
                        : placed.box.width,
                    height: placed.id == _dragId
                        ? _dragSize.height
                        : placed.box.height,
                    child: IgnorePointer(
                      child: AnimatedScale(
                        scale: placed.id == _dragId ? 1.05 : 1.0,
                        duration: animDuration,
                        curve: Motion.standard,
                        onEnd: () {
                          if (_dragId == null && placed.id == _liftedId) {
                            setState(() => _liftedId = null);
                          }
                        },
                        child: AnimatedOpacity(
                          opacity: placed.id == _dragId
                              ? 0.96
                              : placed.visible
                              ? 1.0
                              : 0.52,
                          duration: animDuration,
                          child: BackdropGroup(
                            backdropKey: placed.id == _liftedId
                                ? _liftedBackdrop
                                : gridBackdrop,
                            child: itemById[placed.id]!.child,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
