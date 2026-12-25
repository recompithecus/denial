part of 'desktop_system_bar.dart';

/// What the strip gives up when it runs out of room, in this order. The
/// function behind each stays: load and tray move into the "More" menu, the
/// song is in the music menu, the date in the dashboard, the charge in the
/// power settings, and Do Not Disturb and the plugins' marks keep their
/// glyphs. The marks move into "More" last of all.
enum _LineFold { song, date, load, stateWords, tray, percent, marks }

/// The bar as one opaque strip ([ShellTopBarStyle.line]): workspaces first,
/// then room, then everything else with the time last.
class _LineSystemBar extends ConsumerStatefulWidget {
  const _LineSystemBar({
    required this.monitorId,
    required this.side,
    required this.marks,
  });

  final int monitorId;
  final PanelEdge side;
  final List<ShellStatusMark> marks;

  @override
  ConsumerState<_LineSystemBar> createState() => _LineSystemBarState();
}

class _LineSystemBarState extends ConsumerState<_LineSystemBar> {
  int get monitorId => widget.monitorId;
  PanelEdge get side => widget.side;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  /// A theme's font may arrive after the first frame, and other widths with
  /// it.
  void _fontsChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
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
      marks: [for (final mark in widget.marks) ?mark.watch(context, ref)],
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
    return ShellBackdropBlur(
      blur: look.ground.a < 1,
      blendMode: BlendMode.srcOver,
      child: ColoredBox(
        color: look.ground,
        child: Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(
            builder: (context, box) {
              final measure = _LineMeasure(context, look, facts);
              return side.isHorizontal
                  ? _across(context, look, facts, measure, box.maxWidth)
                  : _down(
                      context,
                      look,
                      facts,
                      measure.foldsDown(box.maxHeight),
                    );
            },
          ),
        ),
      ),
    );
  }

  Widget _across(
    BuildContext context,
    _LineLook look,
    _LineFacts facts,
    _LineMeasure measure,
    double room,
  ) {
    final bar = look.bar;
    final folds = measure.foldsFor(room);
    final loadFolded = facts.loads.isNotEmpty && folds.contains(_LineFold.load);
    final trayFolded = facts.tray > 0 && folds.contains(_LineFold.tray);
    final marksFolded =
        facts.marks.isNotEmpty && folds.contains(_LineFold.marks);
    final words = !folds.contains(_LineFold.stateWords);
    final groups = <Widget>[
      if (facts.statesShown(folds) > 0)
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (facts.doNotDisturb) _LineDoNotDisturb(words: words),
            if (!marksFolded)
              for (final mark in facts.marks)
                _LineMark(
                  monitorId: monitorId,
                  side: side,
                  mark: mark,
                  words: words,
                ),
          ],
        ),
      if (facts.song != null)
        _LineMusic(
          monitorId: monitorId,
          side: side,
          song: folds.contains(_LineFold.song) ? null : facts.song,
        ),
      if (facts.loads.isNotEmpty && !loadFolded)
        _LineLoad(monitorId: monitorId, side: side),
      if (facts.tray > 0 && !trayFolded) _LineTray(side: side),
      if (loadFolded || trayFolded || marksFolded)
        _LineMore(
          monitorId: monitorId,
          side: side,
          load: loadFolded,
          tray: trayFolded,
          marks: marksFolded ? facts.marks : const [],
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
    final ends = Row(
      mainAxisSize: MainAxisSize.min,
      // As deep as the bar, so that the screen's edge hits an item.
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups) ...[SizedBox(width: bar.groupGap), group],
      ],
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: bar.edgeInset),
      child: measure.endsLength(folds) > room - 2 * bar.edgeInset
          // A theme's own sizes, or very large text: the time stays in sight
          // and the rest scrolls to it.
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (facts.workspaces > 0)
                    _LineWorkspaces(monitorId: monitorId, horizontal: true),
                  ends,
                ],
              ),
            )
          : Row(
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
                ends,
              ],
            ),
    );
  }

  /// On the left or right edge the strip is too narrow for words: glyphs one
  /// under the other, the load always in "More".
  Widget _down(
    BuildContext context,
    _LineLook look,
    _LineFacts facts,
    Set<_LineFold> folds,
  ) {
    final bar = look.bar;
    final trayFolded = facts.tray > 0 && folds.contains(_LineFold.tray);
    final marksFolded =
        facts.marks.isNotEmpty && folds.contains(_LineFold.marks);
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
          if (!marksFolded)
            for (final mark in facts.marks)
              _LineMark(monitorId: monitorId, side: side, mark: mark),
          if (facts.song != null) _LineMusic(monitorId: monitorId, side: side),
          if (facts.tray > 0 && !trayFolded) _LineTray(side: side),
          if (facts.loads.isNotEmpty || trayFolded || marksFolded)
            _LineMore(
              monitorId: monitorId,
              side: side,
              load: facts.loads.isNotEmpty,
              tray: trayFolded,
              marks: marksFolded ? facts.marks : const [],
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
    required this.marks,
    required this.loads,
    required this.tray,
    required this.battery,
    required this.date,
    required this.time,
  });

  final int workspaces;
  final bool doNotDisturb;
  final String? song;

  /// What plugins show as on.
  final List<StatusMarkState> marks;

  /// The name of every meter: the CPU's and each GPU's.
  final List<String> loads;

  /// How many apps are in the tray.
  final int tray;

  /// How many things that are on the strip itself shows.
  int statesShown(Set<_LineFold> folds) =>
      (doNotDisturb ? 1 : 0) +
      (folds.contains(_LineFold.marks) ? 0 : marks.length);

  final int? battery;
  final String date;
  final String time;
}

/// How long the strip's items are, from the same words, styles and tokens
/// they are drawn with.
class _LineMeasure {
  _LineMeasure(this.context, this.look, this.facts);

  final BuildContext context;
  final _LineLook look;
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

  double _length(Set<_LineFold> folds) =>
      2 * _bar.edgeInset + _workspaces + endsLength(folds);

  double get _workspaces => facts.workspaces * _bar.item;

  /// Everything after the workspaces, a gap before each group.
  double endsLength(Set<_LineFold> folds) {
    double words(String words, [TextStyle? style]) =>
        text(context, words, style ?? look.words);
    bool folded(_LineFold fold) => folds.contains(fold);
    final strings = context.pluginStrings;
    double state(String label) => _item(
      _bar.glyph +
          (folded(_LineFold.stateWords)
              ? 0
              : _bar.itemGap + math.min(_bar.songWidth, words(label))),
    );
    final groups = <double>[
      if (facts.statesShown(folds) > 0)
        (facts.doNotDisturb ? state(strings.doNotDisturb) : 0) +
            (folded(_LineFold.marks)
                ? 0
                : facts.marks.fold(0, (sum, mark) => sum + state(mark.label))),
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
          facts.tray > 0 && folded(_LineFold.tray) ||
          facts.marks.isNotEmpty && folded(_LineFold.marks))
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
    return groups.fold<double>(0, (sum, group) => sum + _bar.groupGap + group);
  }

  /// What gives way on a strip [room] high on a side edge: the tray, then
  /// the marks.
  Set<_LineFold> foldsDown(double room) {
    bool fits(Set<_LineFold> folds) {
      final tray = facts.tray > 0 && folds.contains(_LineFold.tray);
      final marks = facts.marks.isNotEmpty && folds.contains(_LineFold.marks);
      final items =
          facts.workspaces +
          (tray ? 0 : facts.tray) +
          facts.statesShown(folds) +
          (facts.song == null ? 0 : 1) +
          (facts.loads.isEmpty && !tray && !marks ? 0 : 1) +
          (facts.battery == null ? 0 : 1);
      return items * _bar.item +
              _LineClock.stackHeight(context, look, facts.time) +
              2 * _bar.edgeInset <=
          room;
    }

    return const [
      <_LineFold>{},
      {_LineFold.tray},
    ].firstWhere(fits, orElse: () => const {_LineFold.tray, _LineFold.marks});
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
