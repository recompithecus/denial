part of 'desktop_system_bar.dart';

/// Something on the strip that acts on a click. Its press area is as deep as
/// the bar, so the screen's edge hits it; what lights up is the item.
class _LineItem extends StatefulWidget {
  const _LineItem({
    required this.label,
    required this.onPressed,
    required this.child,
    this.open = false,
    this.inset,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final Widget child;

  /// Its menu shows.
  final bool open;

  /// The item's edge to its content; the theme's when null.
  final double? inset;

  @override
  State<_LineItem> createState() => _LineItemState();
}

class _LineItemState extends State<_LineItem> {
  var _hovered = false;
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final lit = _hovered || _focused || widget.open;
    return Semantics(
      button: true,
      label: widget.label,
      onTap: widget.onPressed,
      child: ExcludeSemantics(
        child: InkWell(
          mouseCursor: context.presentationServices.linkCursor,
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(
            ShellMediaColors.transparentDark,
          ),
          onTap: widget.onPressed,
          onHover: (value) => setState(() => _hovered = value),
          onFocusChange: (value) => setState(() => _focused = value),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: look.bar.item),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: lit ? look.lit : null,
                  borderRadius: BorderRadius.all(look.itemCorner),
                  border: _focused ? Border.all(color: look.ink) : null,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.inset ?? look.bar.itemInset,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: widget.child,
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

/// A glyph and, with room for them, its words.
class _LineGlyph extends StatelessWidget {
  const _LineGlyph({required this.icon, this.words, this.on = false})
    : _onWords = false;

  /// What is on for as long as the strip shows it, Do Not Disturb or a
  /// plugin's mark: its words are in the accent too.
  const _LineGlyph.state({required this.icon, this.words})
    : on = true,
      _onWords = true;

  final IconData icon;
  final String? words;

  /// Draws the glyph in the accent.
  final bool on;
  final bool _onWords;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ShellIcon(
          icon,
          size: look.bar.glyph,
          color: on ? look.on : look.second,
        ),
        if (words case final words?) ...[
          SizedBox(width: look.bar.itemGap),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: look.bar.songWidth),
            child: Text(
              words,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _onWords
                  ? look.words.copyWith(color: look.on)
                  : look.words,
            ),
          ),
        ],
      ],
    );
  }
}

class _LineWorkspaces extends ConsumerWidget {
  const _LineWorkspaces({required this.monitorId, required this.horizontal});

  final int monitorId;
  final bool horizontal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = context.workspaceServices;
    final status = ref.watch(services.workspace(monitorId));
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var workspace = 1; workspace <= status.count; workspace += 1)
          _LineWorkspace(
            key: ValueKey<String>('system-bar-workspace-$workspace'),
            workspace: workspace,
            current: workspace == status.active,
            occupied: status.occupied.contains(workspace),
            onPressed: () => services.switchWorkspace(
              monitorId: monitorId,
              workspaceId: workspace,
            ),
          ),
      ],
    );
  }
}

class _LineWorkspace extends StatefulWidget {
  const _LineWorkspace({
    required this.workspace,
    required this.current,
    required this.occupied,
    required this.onPressed,
    super.key,
  });

  final int workspace;
  final bool current;
  final bool occupied;
  final VoidCallback onPressed;

  @override
  State<_LineWorkspace> createState() => _LineWorkspaceState();
}

class _LineWorkspaceState extends State<_LineWorkspace> {
  @override
  void initState() {
    super.initState();
    if (widget.current) _show();
  }

  @override
  void didUpdateWidget(covariant _LineWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current && !oldWidget.current) _show();
  }

  /// Workspaces that do not all fit scroll to the current one.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) unawaited(Scrollable.ensureVisible(context, alignment: 0.5));
  });

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final strings = context.pluginStrings;
    final state = widget.occupied
        ? strings.workspaceOccupied
        : strings.workspaceEmpty;
    return Semantics(
      selected: widget.current,
      child: _LineItem(
        label:
            '${strings.workspaceLabel(widget.workspace)}, $state'
            '${widget.current ? ', ${strings.workspaceActive}' : ''}',
        onPressed: widget.onPressed,
        inset: 0,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: widget.current ? look.current : null,
            borderRadius: BorderRadius.all(look.itemCorner),
          ),
          child: SizedBox.square(
            dimension: look.bar.item,
            child: Center(
              child: Text(
                strings.numberValue(widget.workspace),
                maxLines: 1,
                style: widget.current
                    ? look.strong.copyWith(
                        color: look.theme.inkOn(look.ink, [look.current]),
                      )
                    : widget.occupied
                    ? look.words
                    : look.quiet,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown only while Do Not Disturb is on.
class _LineDoNotDisturb extends StatelessWidget {
  const _LineDoNotDisturb({required this.words, this.inset});

  final bool words;
  final double? inset;

  @override
  Widget build(BuildContext context) {
    final label = context.pluginStrings.doNotDisturb;
    return _LineItem(
      key: const ValueKey<String>('system-bar-do-not-disturb'),
      label: label,
      inset: inset,
      onPressed: context.desktopServices.openDashboard,
      child: _LineGlyph.state(
        icon: Icons.bedtime_rounded,
        words: words ? label : null,
      ),
    );
  }
}

class _LineBattery extends ConsumerWidget {
  const _LineBattery({required this.percent, this.inset});

  static const Size glyph = Size(24, 14);

  final bool percent;
  final double? inset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = _LineLook.of(context);
    final strings = context.pluginStrings;
    final status = ref.watch(context.telemetryServices.battery);
    final capacity = status.capacity ?? 0;
    final ink = look.second;
    return _LineItem(
      key: systemBarBatteryButtonKey,
      label:
          '${strings.batteryTitle}, ${strings.batteryLine(status.charging ? 'charging' : 'discharging', capacity)}',
      inset: inset,
      onPressed: context.desktopServices.openPowerSettings,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: glyph,
              painter: _BatteryLevelPainter(
                level: capacity / 100,
                charging: status.charging,
                accent: ink,
                outline: ink,
                // The bolt stands on the charge once that reaches it.
                foreground: capacity >= 50 ? look.ground : look.ink,
                cornerRadiusScale: look.theme.cornerRadiusScale,
              ),
            ),
          ),
          if (percent) ...[
            SizedBox(width: look.bar.itemGap),
            Text(_percent(context, capacity), maxLines: 1, style: look.words),
          ],
        ],
      ),
    );
  }
}

class _LineClock extends StatelessWidget {
  const _LineClock({required this.date, required this.time}) : stacked = false;

  /// For a side edge: hours over minutes.
  const _LineClock.stacked({required this.time}) : date = null, stacked = true;

  final String? date;
  final String time;
  final bool stacked;

  static List<String> _lines(String time) => [
    for (final part in time.split(RegExp(r'[:\s]')))
      if (part.isNotEmpty) part,
  ];

  static double _lineHeight(BuildContext context, _LineLook look) =>
      MediaQuery.textScalerOf(context).scale(look.time.fontSize!) +
      look.bar.itemGap / 2;

  static double stackHeight(
    BuildContext context,
    _LineLook look,
    String time,
  ) => _lines(time).length * _lineHeight(context, look) + 2 * look.bar.itemGap;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    return _LineItem(
      key: systemBarClockButtonKey,
      label: context.pluginStrings.openDashboard,
      inset: stacked ? 0 : null,
      onPressed: context.desktopServices.openDashboard,
      child: stacked
          ? Padding(
              padding: EdgeInsets.symmetric(vertical: look.bar.itemGap),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final line in _lines(time))
                    SizedBox(
                      height: _lineHeight(context, look),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(line, style: look.time),
                      ),
                    ),
                ],
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (date case final date?) ...[
                  Text(date, maxLines: 1, style: look.words),
                  SizedBox(width: look.bar.itemGap),
                ],
                Text(time, maxLines: 1, style: look.time),
              ],
            ),
    );
  }
}

/// The tray's apps as squares of the bar's depth; the host keeps their icons,
/// clicks and menus.
class _LineTray extends StatelessWidget {
  const _LineTray({required this.side});

  final PanelEdge side;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final gap = look.bar.menuGap;
    return _LineTrayHost(
      horizontal: side.isHorizontal,
      builder: side.isHorizontal ? _across : _down,
      menuAlignment: switch (side) {
        PanelEdge.left => AlignmentDirectional.topEnd,
        PanelEdge.bottom || PanelEdge.right => AlignmentDirectional.topStart,
        _ => AlignmentDirectional.bottomStart,
      },
      menuOffset: side.isHorizontal ? Offset(0, gap) : Offset(gap, 0),
    );
  }

  static Widget _across(BuildContext context, ShellTrayItemView item) =>
      SizedBox(
        width: _LineLook.of(context).bar.item,
        child: _LineTrayItem(item: item, child: item.icon),
      );

  static Widget _down(BuildContext context, ShellTrayItemView item) => SizedBox(
    height: _LineLook.of(context).bar.item,
    child: _LineTrayItem(item: item, child: item.icon),
  );
}

/// The host's tray, laid out by [builder]. The host gets a context under the
/// scope, so that one which reads it there finds it.
class _LineTrayHost extends StatelessWidget {
  const _LineTrayHost({
    required this.horizontal,
    required this.builder,
    required this.menuAlignment,
    required this.menuOffset,
  });

  final bool horizontal;
  final Widget Function(BuildContext, ShellTrayItemView) builder;
  final AlignmentGeometry menuAlignment;
  final Offset menuOffset;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    return ShellTrayItemScope(
      builder: builder,
      icon: look.bar.trayIcon,
      menuAlignment: menuAlignment,
      menuOffset: menuOffset,
      child: Builder(
        builder: (context) => context.trayServices.buildSystemTray(
          context,
          horizontal: horizontal,
          foregroundColor: look.on,
        ),
      ),
    );
  }
}

/// One app of the tray, lit as the bar's own items are.
class _LineTrayItem extends StatefulWidget {
  const _LineTrayItem({required this.item, required this.child, this.row});

  final ShellTrayItemView item;
  final Widget child;

  /// In a menu: the row's height; null is a square on the bar.
  final double? row;

  @override
  State<_LineTrayItem> createState() => _LineTrayItemState();
}

class _LineTrayItemState extends State<_LineTrayItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final item = widget.item;
    final row = widget.row;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Center(
        heightFactor: 1,
        child: Container(
          height: row ?? look.bar.item,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _hovered || item.focused || item.menuOpen ? look.lit : null,
            borderRadius: BorderRadius.all(look.itemCorner),
            border: item.focused ? Border.all(color: look.ink) : null,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
