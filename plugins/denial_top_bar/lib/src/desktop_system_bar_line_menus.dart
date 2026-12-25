part of 'desktop_system_bar.dart';

/// An item that opens a menu beside the bar. The menu stays until a press
/// outside it, on the shell or on a window, or Escape.
class _LineMenuItem extends StatefulWidget {
  const _LineMenuItem({
    required this.monitorId,
    required this.side,
    required this.label,
    required this.menu,
    required this.child,
    this.inset,
    super.key,
  });

  final int monitorId;
  final PanelEdge side;
  final String label;
  final WidgetBuilder menu;
  final Widget child;
  final double? inset;

  @override
  State<_LineMenuItem> createState() => _LineMenuItemState();
}

class _LineMenuItemState extends State<_LineMenuItem> {
  final OverlayPortalController _portal = OverlayPortalController();
  final FocusScopeNode _focus = FocusScopeNode(debugLabel: 'System bar menu');

  void _toggle() {
    if (_portal.isShowing) {
      _close();
      return;
    }
    setState(_portal.show);
    // Escape reaches the menu once it is built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _portal.isShowing) _focus.requestFocus();
    });
  }

  void _close() {
    if (_portal.isShowing) setState(_portal.hide);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Widget _menu(BuildContext context, OverlayChildLayoutInfo layout) {
    if (layout.childPaintTransform.determinant() == 0) {
      return const SizedBox.shrink();
    }
    final look = _LineLook.of(context);
    final services = ShellServicesScope.of(context);
    return Consumer(
      builder: (context, ref, child) {
        final overlay = Offset.zero & layout.overlaySize;
        final output = ref
            .watch(services.monitorBounds(widget.monitorId))
            ?.intersect(overlay);
        return Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _LineMenuLayout(
              anchor: MatrixUtils.transformRect(
                layout.childPaintTransform,
                Offset.zero & layout.childSize,
              ),
              room: output == null || output.isEmpty ? overlay : output,
              side: widget.side,
              gap: look.bar.menuGap,
              leastWidth: look.bar.menuWidth,
            ),
            child: child,
          ),
        );
      },
      child: ShellInputRegion(
        debugLabel: 'System bar menu',
        child: FocusScope(
          node: _focus,
          onKeyEvent: (_, event) {
            if (event.logicalKey != LogicalKeyboardKey.escape) {
              return KeyEventResult.ignored;
            }
            if (event is KeyDownEvent) _close();
            return KeyEventResult.handled;
          },
          child: _LineMenuPanel(child: Builder(builder: widget.menu)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ShellOutsidePressScope(
    debugLabel: 'System bar menu',
    active: _portal.isShowing,
    keyboardPolicy: ShellKeyboardPolicy.capture,
    onOutsidePress: _close,
    child: ShellInputRegion(
      debugLabel: 'System bar menu item',
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _portal,
        overlayChildBuilder: _menu,
        child: _LineItem(
          label: widget.label,
          open: _portal.isShowing,
          inset: widget.inset,
          onPressed: _toggle,
          child: widget.child,
        ),
      ),
    ),
  );
}

/// Beside the bar, in line with the item, inside the item's output.
class _LineMenuLayout extends SingleChildLayoutDelegate {
  const _LineMenuLayout({
    required this.anchor,
    required this.room,
    required this.side,
    required this.gap,
    required this.leastWidth,
  });

  final Rect anchor;
  final Rect room;
  final PanelEdge side;
  final double gap;
  final double leastWidth;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final height = switch (side) {
      PanelEdge.top => room.bottom - anchor.bottom - 2 * gap,
      PanelEdge.bottom => anchor.top - room.top - 2 * gap,
      _ => room.height - 2 * gap,
    };
    final width = math.max(0.0, math.min(leastWidth, room.width - 2 * gap));
    return BoxConstraints.tightFor(width: width)
        .copyWith(minHeight: 0, maxHeight: math.max(0, height));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final wanted = switch (side) {
      PanelEdge.top => Offset(
        anchor.right - childSize.width,
        anchor.bottom + gap,
      ),
      PanelEdge.bottom => Offset(
        anchor.right - childSize.width,
        anchor.top - childSize.height - gap,
      ),
      PanelEdge.left => Offset(
        anchor.right + gap,
        anchor.bottom - childSize.height,
      ),
      PanelEdge.right || PanelEdge.hidden => Offset(
        anchor.left - childSize.width - gap,
        anchor.bottom - childSize.height,
      ),
    };
    double within(double value, double least, double most) =>
        value.clamp(least, math.max(least, most)).toDouble();
    return Offset(
      within(wanted.dx, room.left + gap, room.right - childSize.width - gap),
      within(wanted.dy, room.top, room.bottom - childSize.height),
    );
  }

  @override
  bool shouldRelayout(_LineMenuLayout old) =>
      old.anchor != anchor ||
      old.room != room ||
      old.side != side ||
      old.gap != gap ||
      old.leastWidth != leastWidth;
}

/// A menu's floating panel, with the theme's line and shadow.
class _LineMenuPanel extends StatelessWidget {
  const _LineMenuPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final space = look.theme.space(ShellDensity.pointer);
    final corners = BorderRadius.all(look.menuCorner);
    return DecoratedBox(
      decoration: ShellSurfaceDecoration(
        color: look.ground,
        borderRadius: corners,
        border: look.theme.floatingBorder(ShellDensity.pointer),
        boxShadow: look.theme.floatingShadow(
          ShellDensity.pointer,
          own: [
            BoxShadow(
              color: look.theme.colors.shadow,
              blurRadius: space.xl,
              offset: Offset(0, space.m),
            ),
          ],
        ),
      ),
      child: ShellBackdropBlur(
        blur: look.ground.a < 1,
        borderRadius: corners,
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(look.bar.menuInset),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// What a plugin shows as on: its glyph in the accent. A click names it.
class _LineMark extends StatelessWidget {
  const _LineMark({
    required this.monitorId,
    required this.side,
    required this.mark,
  });

  final int monitorId;
  final PanelEdge side;
  final StatusMarkState mark;

  @override
  Widget build(BuildContext context) => _LineMenuItem(
    key: ValueKey<String>('system-bar-mark-${mark.label}'),
    monitorId: monitorId,
    side: side,
    label: mark.label,
    inset: side.isHorizontal ? null : 0,
    menu: (_) => _LineMenuRow(title: mark.label),
    child: _LineGlyph(icon: mark.icon, on: true),
  );
}

/// The music glyph, in the accent while a player plays.
class _LineMusic extends ConsumerWidget {
  const _LineMusic({required this.monitorId, required this.side, this.song});

  final int monitorId;
  final PanelEdge side;
  final String? song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(
      context.mediaServices.media.select(
        (media) => media.value?.playing ?? false,
      ),
    );
    return _LineMenuItem(
      key: const ValueKey<String>('system-bar-media'),
      monitorId: monitorId,
      side: side,
      label: context.pluginStrings.mediaControls,
      inset: side.isHorizontal ? null : 0,
      menu: (_) => const _LineMediaMenu(),
      child: _LineGlyph(
        icon: Icons.music_note_rounded,
        words: song,
        on: playing,
      ),
    );
  }
}

/// The song, how far it is, and its controls as words.
class _LineMediaMenu extends ConsumerStatefulWidget {
  const _LineMediaMenu();

  @override
  ConsumerState<_LineMediaMenu> createState() => _LineMediaMenuState();
}

class _LineMediaMenuState extends ConsumerState<_LineMediaMenu> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      _MediaStatusModuleState._positionInterval,
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final bar = look.bar;
    final strings = context.pluginStrings;
    final commands = ref.read(context.mediaServices.mediaCommands);
    final playback =
        ref.watch(context.mediaServices.media).value ?? commands.current;
    final position = playback.positionAt(DateTime.now());
    final length = playback.length;
    return Padding(
      padding: EdgeInsets.all(bar.itemInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            playback.title.isNotEmpty ? playback.title : playback.identity,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: look.strong,
          ),
          if (playback.artistLabel.isNotEmpty)
            Text(
              playback.artistLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: look.words,
            ),
          if (length > Duration.zero) ...[
            SizedBox(height: bar.itemInset),
            LinearProgressIndicator(
              minHeight: bar.itemGap / 2,
              value: (position.inMilliseconds / length.inMilliseconds)
                  .clamp(0.0, 1.0)
                  .toDouble(),
              borderRadius: BorderRadius.all(look.itemCorner),
              color: look.second,
              backgroundColor: look.current,
            ),
            SizedBox(height: bar.itemGap),
            Text(
              '${formatMediaTime(position)} / ${formatMediaTime(length)}',
              style: look.quiet,
            ),
          ],
          SizedBox(height: bar.itemGap),
          Wrap(
            spacing: bar.itemInset * 2,
            children: [
              _LineMediaAction(
                word: strings.mediaPrevious,
                onPressed: playback.canGoPrevious ? commands.previous : null,
              ),
              _LineMediaAction(
                word: playback.playing ? strings.mediaPause : strings.mediaPlay,
                onPressed:
                    (playback.playing ? playback.canPause : playback.canPlay)
                    ? commands.playPause
                    : null,
              ),
              _LineMediaAction(
                word: strings.mediaNext,
                onPressed: playback.canGoNext ? commands.next : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LineMediaAction extends StatelessWidget {
  const _LineMediaAction({required this.word, required this.onPressed});

  final String word;
  final Future<void> Function()? onPressed;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final action = onPressed;
    final height = look.bar.item + look.bar.itemGap;
    final text = SizedBox(
      height: height,
      child: Center(
        widthFactor: 1,
        child: Text(
          word,
          style: action == null
              ? look.strong.copyWith(color: look.third)
              : look.strong,
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: action != null,
      child: action == null
          ? text
          : InkWell(
              mouseCursor: context.presentationServices.linkCursor,
              splashFactory: NoSplash.splashFactory,
              borderRadius: BorderRadius.all(look.itemCorner),
              hoverColor: look.lit,
              focusColor: look.lit,
              highlightColor: look.lit,
              onTap: () => unawaited(action()),
              child: text,
            ),
    );
  }
}

/// Every meter's load and heat. A click shows their graphs.
class _LineLoad extends ConsumerWidget {
  const _LineLoad({required this.monitorId, required this.side});

  final int monitorId;
  final PanelEdge side;

  /// Values keep the room of the longest one, so that a sample moves nothing.
  static double _loadRoom(BuildContext context, _LineLook look) =>
      _LineMeasure.text(context, _percent(context, 100), look.words);
  static double _heatRoom(BuildContext context, _LineLook look) =>
      _LineMeasure.text(context, _celsius(context, 100), look.words);

  static double length(
    BuildContext context,
    _LineLook look,
    List<String> names,
  ) =>
      names.fold<double>(
        0,
        (sum, name) =>
            sum +
            _LineMeasure.text(context, name, look.quiet) +
            look.bar.itemGap +
            _loadRoom(context, look) +
            _heatRoom(context, look),
      ) +
      look.bar.itemInset * (names.length - 1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = _LineLook.of(context);
    final meters = _meters(context, ref);
    return _LineMenuItem(
      key: const ValueKey<String>('system-bar-load'),
      monitorId: monitorId,
      side: side,
      label: [for (final (name, _) in meters) name].join(', '),
      menu: (_) => const _LineMoreMenu(load: true, tray: false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, (name, series)) in meters.indexed) ...[
            if (index > 0) SizedBox(width: look.bar.itemInset),
            Text(name, maxLines: 1, style: look.quiet),
            SizedBox(width: look.bar.itemGap),
            SizedBox(
              width: _loadRoom(context, look),
              child: Text(
                _loadOf(context, series),
                maxLines: 1,
                style: look.words,
              ),
            ),
            SizedBox(
              width: _heatRoom(context, look),
              child: Text(
                _heatOf(context, series),
                maxLines: 1,
                style: look.words,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

List<(String, LoadSeries)> _meters(BuildContext context, WidgetRef ref) {
  final cpu = ref.watch(context.telemetryServices.cpu);
  return [
    if (cpu.current != null) (context.pluginStrings.metricCpu, cpu),
    for (final gpu in ref.watch(context.telemetryServices.gpus))
      (gpu.label, gpu.series),
  ];
}

// A load needs two samples; until then there is no value, not 0 %.
String _loadOf(BuildContext context, LoadSeries series) =>
    switch (series.current) {
      final current? => _percent(context, (current * 100).round()),
      null => '–',
    };

String _heatOf(BuildContext context, LoadSeries series) =>
    switch (series.temperatureC) {
      final heat? => _celsius(context, heat.round()),
      null => '',
    };

/// Opens what did not fit on the strip.
class _LineMore extends ConsumerWidget {
  const _LineMore({
    required this.monitorId,
    required this.side,
    required this.load,
    required this.tray,
    required this.marks,
  });

  final int monitorId;
  final PanelEdge side;
  final bool load;
  final bool tray;
  final List<StatusMarkState> marks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = _LineLook.of(context);
    final word = context.pluginStrings.moreItems;
    final asks = tray && ref.watch(context.trayServices.trayWantsAttention);
    return _LineMenuItem(
      key: const ValueKey<String>('system-bar-more'),
      monitorId: monitorId,
      side: side,
      label: word,
      inset: side.isHorizontal ? null : 0,
      menu: (_) => _LineMoreMenu(load: load, tray: tray, marks: marks),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          word,
          maxLines: 1,
          // An app in the tray asks for the user, as its icon would show.
          style: asks ? look.words.copyWith(color: look.on) : look.words,
        ),
      ),
    );
  }
}

/// A row per meter with its graph, then a row per app in the tray.
class _LineMoreMenu extends ConsumerWidget {
  const _LineMoreMenu({
    required this.load,
    required this.tray,
    this.marks = const [],
  });

  final bool load;
  final bool tray;
  final List<StatusMarkState> marks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = _LineLook.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (load)
          for (final (name, series) in _meters(context, ref))
            _LineMenuRow(
              title: name,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      size: _graph,
                      painter: _SparklinePainter(
                        history: series.history,
                        accent: look.third,
                      ),
                    ),
                  ),
                  SizedBox(width: look.bar.itemInset),
                  Text(
                    [
                      _loadOf(context, series),
                      if (series.temperatureC != null) _heatOf(context, series),
                    ].join(', '),
                    style: look.words,
                  ),
                ],
              ),
            ),
        for (final mark in marks)
          _LineMenuRow(
            leading: _LineGlyph(icon: mark.icon, on: true),
            title: mark.label,
          ),
        if (tray) ...[
          if (load || marks.isNotEmpty) SizedBox(height: look.bar.itemInset),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: look.bar.itemInset,
              vertical: look.bar.itemGap,
            ),
            child: Text(context.pluginStrings.trayApps, style: look.quiet),
          ),
          ShellTrayItemScope(
            builder: _trayRow,
            icon: look.bar.trayIcon,
            menuAlignment: AlignmentDirectional.topEnd,
            menuOffset: Offset(look.bar.menuGap, 0),
            child: context.trayServices.buildSystemTray(
              context,
              horizontal: false,
              foregroundColor: look.on,
            ),
          ),
        ],
      ],
    );
  }

  static Widget _trayRow(BuildContext context, ShellTrayItemView item) =>
      _LineTrayItem(
        item: item,
        row: _LineLook.of(context).bar.menuRow,
        child: _LineMenuRow(leading: item.icon, title: item.title),
      );

  static const Size _graph = Size(38, 14);
}
