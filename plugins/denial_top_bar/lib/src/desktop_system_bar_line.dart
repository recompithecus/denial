part of 'desktop_system_bar.dart';

/// What the strip gives up when it runs out of room, in this order. The
/// function behind each stays: load and tray move into the "More" menu, the
/// song is in the music menu, the date in the dashboard, the charge in the
/// power settings and Do Not Disturb keeps its glyph.
enum _LineFold { song, date, load, dndWords, tray, percent }

/// The bar as one opaque strip ([ShellTopBarStyle.line]): workspaces first,
/// then room, then everything else with the time last.
class _LineSystemBar extends ConsumerWidget {
  const _LineSystemBar({required this.monitorId, required this.side});

  final int monitorId;
  final PanelEdge side;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ShellTopBarLook.of(context);
    final strings = context.pluginStrings;
    final telemetry = context.telemetryServices;
    final workspaces = ref.watch(context.workspaceServices.workspacesEnabled)
        ? ref.watch(
            context.workspaceServices
                .workspace(monitorId)
                .select((status) => status.count),
          )
        : 0;
    final playback = ref.watch(context.mediaServices.media).value;
    final loads = [
      if (ref.watch(telemetry.cpu.select((cpu) => cpu.current != null)))
        strings.metricCpu,
      ...ref.watch(
        telemetry.gpus.select(
          (gpus) => _Labels([for (final gpu in gpus) gpu.label]),
        ),
      ),
    ];
    final now = ref.watch(telemetry.clock).value ?? DateTime.now();
    final facts = _LineFacts(
      workspaces: workspaces,
      doNotDisturb: ref.watch(context.notificationServices.doNotDisturb),
      song: playback != null && playback.available ? _songOf(playback) : null,
      loads: loads,
      tray: ref.watch(context.trayServices.trayVisible)
          ? ref.watch(
              context.trayServices.trayItemIds.select((ids) => ids.length),
            )
          : 0,
      battery: ref.watch(telemetry.battery.select((it) => it.capacity)),
      date: strings.shortDate(now),
      time: strings.time(now),
    );
    return ColoredBox(
      color: look.ground,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) {
            final measure = _LineMeasure(context, look, facts);
            return side.isHorizontal
                ? _across(context, look, facts, measure.foldsFor(box.maxWidth))
                : _down(context, look, facts, measure.traysIn(box.maxHeight));
          },
        ),
      ),
    );
  }

  Widget _across(
    BuildContext context,
    ShellTopBarLook look,
    _LineFacts facts,
    Set<_LineFold> folds,
  ) {
    final bar = look.bar;
    final loadFolded = facts.loads.isNotEmpty && folds.contains(_LineFold.load);
    final trayFolded = facts.tray > 0 && folds.contains(_LineFold.tray);
    final groups = <Widget>[
      if (facts.doNotDisturb)
        _LineDoNotDisturb(words: !folds.contains(_LineFold.dndWords)),
      if (facts.song != null)
        _LineMusic(
          monitorId: monitorId,
          side: side,
          song: folds.contains(_LineFold.song) ? null : facts.song,
        ),
      if (facts.loads.isNotEmpty && !loadFolded)
        _LineLoad(monitorId: monitorId, side: side),
      if (facts.tray > 0 && !trayFolded)
        Center(
          widthFactor: 1,
          child: context.trayServices.buildSystemTray(
            context,
            horizontal: true,
          ),
        ),
      if (loadFolded || trayFolded)
        _LineMore(
          monitorId: monitorId,
          side: side,
          load: loadFolded,
          tray: trayFolded,
        ),
      Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (facts.battery != null)
            _LineBattery(percent: !folds.contains(_LineFold.percent)),
          _LineClock(
            date: folds.contains(_LineFold.date) ? null : facts.date,
            time: facts.time,
          ),
        ],
      ),
    ];
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: bar.edgeInset),
      child: Row(
        // As deep as the bar, so that the screen's edge hits an item.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: facts.workspaces == 0
                ? const SizedBox.shrink()
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: _LineWorkspaces(
                      monitorId: monitorId,
                      horizontal: true,
                    ),
                  ),
          ),
          for (final group in groups) ...[SizedBox(width: bar.groupGap), group],
        ],
      ),
    );
  }

  /// On the left or right edge the strip is too narrow for words: glyphs one
  /// under the other, the load always in "More".
  Widget _down(
    BuildContext context,
    ShellTopBarLook look,
    _LineFacts facts,
    bool trayFits,
  ) {
    final bar = look.bar;
    final trayFolded = facts.tray > 0 && !trayFits;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: bar.edgeInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: facts.workspaces == 0
                ? const SizedBox.shrink()
                : SingleChildScrollView(
                    child: _LineWorkspaces(
                      monitorId: monitorId,
                      horizontal: false,
                    ),
                  ),
          ),
          if (facts.doNotDisturb)
            const _LineDoNotDisturb(words: false, inset: 0),
          if (facts.song != null) _LineMusic(monitorId: monitorId, side: side),
          if (facts.tray > 0 && !trayFolded)
            Center(
              heightFactor: 1,
              child: context.trayServices.buildSystemTray(
                context,
                horizontal: false,
              ),
            ),
          if (facts.loads.isNotEmpty || trayFolded)
            _LineMore(
              monitorId: monitorId,
              side: side,
              load: facts.loads.isNotEmpty,
              tray: trayFolded,
            ),
          if (facts.battery != null)
            const _LineBattery(percent: false, inset: 0),
          _LineClock.stacked(time: facts.time),
        ],
      ),
    );
  }
}

/// A list of names, equal when its names are.
class _Labels extends Iterable<String> {
  _Labels(this._names);
  final List<String> _names;
  @override
  Iterator<String> get iterator => _names.iterator;
  @override
  bool operator ==(Object other) =>
      other is _Labels && _names.join('\n') == other._names.join('\n');
  @override
  int get hashCode => Object.hashAll(_names);
}

String _songOf(MprisPlaybackState playback) => [
  playback.title.isNotEmpty ? playback.title : playback.identity,
  if (playback.artistLabel.isNotEmpty) playback.artistLabel,
].join(', ');

/// What the strip has to show.
@immutable
class _LineFacts {
  const _LineFacts({
    required this.workspaces,
    required this.doNotDisturb,
    required this.song,
    required this.loads,
    required this.tray,
    required this.battery,
    required this.date,
    required this.time,
  });

  final int workspaces;
  final bool doNotDisturb;
  final String? song;

  /// The name of every meter: the CPU's and each GPU's.
  final List<String> loads;

  /// How many apps are in the tray.
  final int tray;
  final int? battery;
  final String date;
  final String time;
}

/// How long the strip's items are, from the same words, styles and tokens
/// they are drawn with.
class _LineMeasure {
  _LineMeasure(this.context, this.look, this.facts);

  final BuildContext context;
  final ShellTopBarLook look;
  final _LineFacts facts;

  ShellTopBarTokens get _bar => look.bar;

  static double text(BuildContext context, String words, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: words, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return width;
  }

  /// The least folds that make everything fit in [room]. When even all of
  /// them do not, the workspaces scroll in what is left.
  Set<_LineFold> foldsFor(double room) {
    final folds = <_LineFold>{};
    for (final fold in _LineFold.values) {
      if (_length(folds) <= room) break;
      folds.add(fold);
    }
    return folds;
  }

  double _item(double content) => content + 2 * _bar.itemInset;

  double _length(Set<_LineFold> folds) {
    double words(String words, [TextStyle? style]) =>
        text(context, words, style ?? look.words);
    bool folded(_LineFold fold) => folds.contains(fold);
    final strings = context.pluginStrings;
    final groups = <double>[
      if (facts.workspaces > 0) facts.workspaces * _bar.item,
      if (facts.doNotDisturb)
        _item(
          _bar.glyph +
              (folded(_LineFold.dndWords)
                  ? 0
                  : _bar.itemGap + words(strings.doNotDisturb)),
        ),
      if (facts.song case final song?)
        _item(
          _bar.glyph +
              (folded(_LineFold.song)
                  ? 0
                  : _bar.itemGap + math.min(_bar.songWidth, words(song))),
        ),
      if (facts.loads.isNotEmpty && !folded(_LineFold.load))
        _item(_LineLoad.length(context, look, facts.loads)),
      if (facts.tray > 0 && !folded(_LineFold.tray)) facts.tray * _bar.item,
      if (facts.loads.isNotEmpty && folded(_LineFold.load) ||
          facts.tray > 0 && folded(_LineFold.tray))
        _item(words(strings.moreItems)),
      (facts.battery == null
              ? 0
              : _item(
                  _LineBattery.glyph.width +
                      (folded(_LineFold.percent)
                          ? 0
                          : _bar.itemGap +
                                words(_percent(context, facts.battery!))),
                )) +
          _item(
            words(facts.time, look.time) +
                (folded(_LineFold.date) ? 0 : words(facts.date) + _bar.itemGap),
          ),
    ];
    return 2 * _bar.edgeInset +
        groups.fold<double>(0, (sum, group) => sum + group) +
        _bar.groupGap * (groups.length - 1);
  }

  /// Whether the tray's icons fit a strip [room] high on a side edge.
  bool traysIn(double room) {
    final items =
        facts.workspaces +
        facts.tray +
        (facts.doNotDisturb ? 1 : 0) +
        (facts.song == null ? 0 : 1) +
        (facts.loads.isEmpty ? 0 : 1) +
        (facts.battery == null ? 0 : 1);
    return items * _bar.item +
            _LineClock.stackHeight(context, look, facts.time) +
            2 * _bar.edgeInset <=
        room;
  }
}

String _percent(BuildContext context, int value) {
  final strings = context.pluginStrings;
  return '${strings.numberValue(value)}\u00a0${strings.percentSign}';
}

String _celsius(BuildContext context, int value) {
  final strings = context.pluginStrings;
  return '${strings.numberValue(value)}\u00a0${strings.celsiusUnit}';
}
