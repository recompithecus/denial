import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'strip_item.dart';
import 'strip_look.dart';
import 'strip_measure.dart';
import 'strip_menu.dart';
import 'strip_menus.dart';
import 'strip_plan.dart';

/// The key of a part of the strip, for tests.
ValueKey<String> stripPartKey(StripPart part, [int index = 0]) =>
    ValueKey<String>('strip-${part.name}-$index');

/// The bar as one strip across its edge: `components.topBar: strip`. The
/// same parts as the cards, laid out by [planStrip]; what does not fit is in
/// a menu.
class TopBarStrip extends ConsumerStatefulWidget {
  const TopBarStrip({
    super.key,
    required this.monitorId,
    required this.side,
    this.marks = const [],
  });

  final int monitorId;
  final PanelEdge side;
  final List<ShellStatusMark> marks;

  @override
  ConsumerState<TopBarStrip> createState() => _TopBarStripState();
}

typedef _Part = (StripPart, int);

class _TopBarStripState extends ConsumerState<TopBarStrip>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portal = OverlayPortalController();
  final FocusScopeNode _menuFocus = FocusScopeNode(debugLabel: 'strip menu');
  final StripMeasure _measure = StripMeasure();
  late final AnimationController _opening = MotionController(vsync: this);
  late final CurvedAnimation _entering = CurvedAnimation(
    parent: _opening,
    curve: Motion.md3EmphasizedDecelerate,
    reverseCurve: Curves.linear,
  );

  /// The part whose menu shows, also while it fades out.
  _Part? _shown;
  FocusNode? _focusBefore;

  /// Counts openings, so that one menu's end does not close the next.
  int _opened = 0;

  /// Where that part is and the output it is on, in the strip's own box.
  Rect _item = Rect.zero;
  Rect? _output;

  bool get _open =>
      _shown != null && _opening.status != AnimationStatus.reverse;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  /// A theme's font may arrive after the first frame.
  void _fontsChanged() => setState(_measure.forget);

  @override
  void didUpdateWidget(TopBarStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.side != widget.side) _dropMenu();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _entering.dispose();
    _opening.dispose();
    _menuFocus.dispose();
    _measure.forget();
    super.dispose();
  }

  // The menu ----------------------------------------------------------------

  void _toggle(_Part part, Rect item) {
    if (_open && _shown == part) return _close();
    final box = context.findRenderObject();
    final clip = ShellInputClip.boundsOf(context);
    final motion = context.shellTokens.motion;
    final still = MediaQuery.disableAnimationsOf(context);
    setState(() {
      if (_shown == null) _focusBefore = FocusManager.instance.primaryFocus;
      _shown = part;
      _opened++;
      _item = item;
      _output = box is RenderBox && clip != null
          ? Rect.fromPoints(
              box.globalToLocal(clip.topLeft),
              box.globalToLocal(clip.bottomRight),
            )
          : null;
    });
    _opening
      ..duration = still ? Duration.zero : motion.quick
      ..reverseDuration = still ? Duration.zero : motion.quick * 0.6;
    _portal.show();
    unawaited(_opening.forward(from: 0));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _open) _menuFocus.requestFocus();
    });
  }

  void _close() {
    if (!_open) return;
    _restoreFocus();
    final opened = _opened;
    _opening.reverse().whenCompleteOrCancel(() {
      if (mounted && opened == _opened) _dropMenu();
    });
    if (mounted) setState(() {});
  }

  void _restoreFocus() {
    final before = _focusBefore;
    _focusBefore = null;
    if (_menuFocus.hasFocus && before != null && before.canRequestFocus) {
      before.requestFocus();
    }
  }

  /// The menu goes at once: it faded out, or the part it hung from left.
  void _dropMenu() {
    if (_shown == null) return;
    _shown = null;
    _restoreFocus();
    if (_portal.isShowing) _portal.hide();
    if (mounted) setState(() {});
  }

  Widget _buildMenu(
    BuildContext context,
    OverlayChildLayoutInfo layout,
    StripPlan plan,
    List<StatusMarkState> marks,
  ) {
    final shown = _shown;
    if (shown == null || layout.childPaintTransform.determinant() == 0) {
      return const SizedBox.shrink();
    }
    Rect inOverlay(Rect rect) =>
        MatrixUtils.transformRect(layout.childPaintTransform, rect);
    final whole = Offset.zero & layout.overlaySize;
    final l10n = context.l10n;
    final strings = ShellServicesScope.of(context).strings(context);
    final (label, body) = switch (shown) {
      (StripPart.media, _) => (strings.mediaControls, const StripMediaMenu()),
      (StripPart.battery, _) => (
        strings.batteryTitle,
        StripBatteryMenu(onDone: _close),
      ),
      (StripPart.mark, final index) => (
        marks[index].label,
        StripMenuOwner(marks[index].label),
      ),
      (StripPart.workspaces, _) => (
        l10n.settingsWorkspacesTitle,
        StripWorkspacesMenu(monitorId: widget.monitorId, onDone: _close),
      ),
      _ => (
        l10n.systemBarMore,
        StripMoreMenu(
          load: plan.loadInMore,
          media:
              plan.mediaInMore &&
              (ref
                      .read(ShellServicesScope.of(context).media)
                      .value
                      ?.available ??
                  false),
          marks: plan.trayAndMarksInMore ? marks : const [],
          tray: plan.trayAndMarksInMore,
          onDone: _close,
        ),
      ),
    };
    return StripMenu(
      key: ValueKey(shown),
      anchor: StripMenuAnchor(
        item: inOverlay(_item),
        area: _output == null ? whole : inOverlay(_output!).intersect(whole),
        side: widget.side,
        textDirection: Directionality.of(context),
      ),
      opening: _entering,
      label: label,
      focus: _menuFocus,
      onClose: _close,
      children: [body],
    );
  }

  // The strip ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    final horizontal = widget.side.isHorizontal;
    final services = ShellServicesScope.of(context);
    final shows = _watch(context, services);
    final ground = look.ground;
    return ShellOutsidePressScope(
      debugLabel: 'Top bar menu',
      active: _open,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      onOutsidePress: _close,
      child: ShellInputRegion(
        debugLabel: 'Top bar',
        child: ShellBackdropBlur(
          blur: ground.a < 1,
          blendMode: BlendMode.srcOver,
          child: GestureDetector(
            // The bare strip is outside its menu too.
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _open ? _close : null,
            child: ColoredBox(
              color: ground,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final length = horizontal
                      ? constraints.maxWidth
                      : constraints.maxHeight;
                  final measured = _measure.of(
                    context,
                    look,
                    horizontal,
                    shows,
                  );
                  final plan = planStrip(length, measured);
                  _dropMenuWithout(plan);
                  return OverlayPortal.overlayChildLayoutBuilder(
                    controller: _portal,
                    overlayChildBuilder: (context, layout) =>
                        _buildMenu(context, layout, plan, shows.marks),
                    child: _lay(plan, _StripParts(this, look, shows, plan)),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What the bar shows now, rebuilt for a change that can be seen.
  StripShows _watch(BuildContext context, ShellServices services) {
    final strings = services.strings(context);
    final now = ref.watch(services.clock).value ?? DateTime.now();
    final hasWorkspaces = ref.watch(services.workspacesEnabled);
    return StripShows(
      strings: strings,
      tray: ref.watch(services.trayVisible)
          ? ref.watch(services.trayItemIds).length
          : 0,
      workspaces: hasWorkspaces
          ? ref.watch(services.workspace(widget.monitorId))
          : null,
      workspacesTogether: hasWorkspaces
          ? context.l10n.systemBarWorkspacePosition(
              ref.watch(services.workspace(widget.monitorId)).active,
              ref.watch(services.workspace(widget.monitorId)).count,
            )
          : '',
      media: ref.watch(
        services.media.select((media) {
          final now = media.value;
          return now == null || !now.available
              ? null
              : (title: now.title, playing: now.playing);
        }),
      ),
      marks: [for (final mark in widget.marks) ?mark.watch(context, ref)],
      battery: ref.watch(
        services.battery.select(
          (battery) => battery.capacity == null ? null : battery,
        ),
      ),
      load: [
        for (final gpu in ref.watch(services.gpus))
          (name: gpu.label, words: stripLoadWords(strings, gpu.series)),
        if (ref.watch(services.cpu.select((cpu) => cpu.current != null)))
          (
            name: strings.metricCpu,
            words: ref.watch(
              services.cpu.select((cpu) => stripLoadWords(strings, cpu)),
            ),
          ),
      ],
      date: strings.shortDate(now),
      time: strings.time(now),
    );
  }

  /// The open menu's part may have moved into More, or gone.
  void _dropMenuWithout(StripPlan plan) {
    final shown = _shown;
    if (shown == null) return;
    final slot = plan.slot(shown.$1, shown.$2);
    if (slot == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dropMenu();
      });
      return;
    }
    // Its neighbours may push it along while its menu is open.
    _item = _rectOf(slot);
  }

  Rect _rectOf(StripSlot slot) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return _item;
    final Size(:width, :height) = box.size;
    return widget.side.isHorizontal
        ? Rect.fromLTWH(
            Directionality.of(context) == TextDirection.rtl
                ? width - slot.end
                : slot.start,
            0,
            slot.length,
            height,
          )
        : Rect.fromLTWH(0, slot.start, width, slot.length);
  }

  Widget _lay(StripPlan plan, _StripParts parts) {
    final horizontal = widget.side.isHorizontal;
    final trays = plan.slots.where((slot) => slot.part == StripPart.tray);
    Widget place(double start, double length, Widget child) => horizontal
        ? PositionedDirectional(
            start: start,
            top: 0,
            bottom: 0,
            width: length,
            child: child,
          )
        : Positioned(
            top: start,
            left: 0,
            right: 0,
            height: length,
            child: child,
          );
    final strip = FocusTraversalGroup(
      child: Stack(
        children: [
          // The host draws all tray items as one.
          if (trays.isNotEmpty)
            place(
              trays.first.start,
              trays.last.end - trays.first.start,
              parts.tray(context, horizontal: horizontal),
            ),
          for (final slot in plan.slots)
            if (slot.part != StripPart.tray)
              place(slot.start, slot.length, parts.build(context, slot)),
        ],
      ),
    );
    if (plan.fits) return strip;
    return SingleChildScrollView(
      scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
      child: SizedBox(
        width: horizontal ? plan.length : null,
        height: horizontal ? null : plan.length,
        child: strip,
      ),
    );
  }
}

/// Draws each part of a plan.
class _StripParts {
  const _StripParts(this.strip, this.look, this.shows, this.plan);

  final _TopBarStripState strip;
  final StripLook look;
  final StripShows shows;
  final StripPlan plan;

  bool get _horizontal => strip.widget.side.isHorizontal;

  Widget tray(BuildContext context, {required bool horizontal}) => Listener(
    // The host's own menu opens from here: the strip's goes.
    onPointerDown: (_) => strip._close(),
    child: ShellTrayItemScope(
      builder: horizontal ? _trayAcross : _trayDown,
      menuAlignment: switch (strip.widget.side) {
        PanelEdge.left => AlignmentDirectional.topEnd,
        PanelEdge.bottom || PanelEdge.right => AlignmentDirectional.topStart,
        _ => AlignmentDirectional.bottomStart,
      },
      menuOffset: horizontal
          ? Offset(0, look.menuGap)
          : Offset(look.menuGap, 0),
      child: ShellServicesScope.of(context).buildSystemTray(
        context,
        horizontal: horizontal,
        foregroundColor: look.colors.textPrimary,
      ),
    ),
  );

  static Widget _trayAcross(BuildContext context, ShellTrayItemView item) =>
      SizedBox(
        width: StripLook.of(context).square,
        child: StripTrayPill(
          item: item,
          child: Center(child: item.icon),
        ),
      );

  static Widget _trayDown(BuildContext context, ShellTrayItemView item) =>
      SizedBox(
        height: StripLook.of(context).square,
        child: StripTrayPill(
          item: item,
          child: Center(child: item.icon),
        ),
      );

  Widget build(BuildContext context, StripSlot slot) {
    final services = ShellServicesScope.of(context);
    final StripSlot(:part, :index) = slot;
    final strings = shows.strings;
    final key = stripPartKey(part, index);
    switch (part) {
      case StripPart.workspace:
        final now = shows.workspaces!;
        return StripPressable(
          key: key,
          label: stripWorkspaceLabel(strings, now, index),
          selected: index == now.active,
          onPressed: () => services.switchWorkspace(
            monitorId: strip.widget.monitorId,
            workspaceId: index,
          ),
          child: Center(
            child: Text(
              '$index',
              maxLines: 1,
              style: look.text.copyWith(
                color: index == now.active
                    ? null
                    : now.occupied.contains(index)
                    ? look.colors.textSecondary
                    : look.colors.textTertiary,
              ),
            ),
          ),
        );
      case StripPart.workspaces:
        final now = shows.workspaces!;
        return _opens(
          slot,
          label:
              '${context.l10n.settingsWorkspacesTitle}, '
              '${stripWorkspaceLabel(strings, now, now.active)}',
          words: [StripWord(shows.workspacesTogether)],
        );
      case StripPart.media:
        final media = shows.media!;
        return _opens(
          slot,
          label: '${strings.mediaControls}, ${media.title}',
          glyph: media.playing
              ? Icons.graphic_eq_outlined
              : Icons.music_note_outlined,
          words: [
            if (_horizontal && plan.mediaTitle && media.title.isNotEmpty)
              StripWord(media.title, trims: true),
          ],
        );
      case StripPart.mark:
        final mark = shows.marks[index];
        return _opens(slot, label: mark.label, glyph: mark.icon);
      case StripPart.battery:
        return _opens(
          slot,
          label: stripBatteryLine(strings, shows.battery!),
          glyph: _batteryGlyph(shows.battery!),
          words: [StripWord(shows.batteryValue)],
        );
      case StripPart.load:
        final load = shows.load[index];
        return Semantics(
          key: key,
          container: true,
          label: [load.name, load.words.load, ?load.words.heat].join(' '),
          excludeSemantics: true,
          child: StripWords(
            horizontal: _horizontal,
            steady: true,
            words: [
              StripWord(load.name, quiet: true),
              StripWord(load.words.load),
              if (load.words.heat case final heat?) StripWord(heat),
            ],
          ),
        );
      case StripPart.more:
        return _opens(
          slot,
          label: context.l10n.systemBarMore,
          glyph: Icons.expand_more_outlined,
        );
      case StripPart.clock:
        return StripPressable(
          key: key,
          label: '${shows.date} ${shows.time}, ${strings.openDashboard}',
          onPressed: () {
            strip._close();
            services.openDashboard();
          },
          child: StripWords(
            horizontal: _horizontal,
            words: [
              if (_horizontal)
                StripWord(
                  plan.date ? '${shows.date} ${shows.time}' : shows.time,
                )
              else
                for (final line in shows.timeLines) StripWord(line),
            ],
          ),
        );
      case StripPart.tray:
        throw StateError('the host draws the tray');
    }
  }

  Widget _opens(
    StripSlot slot, {
    required String label,
    IconData? glyph,
    List<StripWord> words = const [],
  }) {
    final part = (slot.part, slot.index);
    final open = strip._open && strip._shown == part;
    return StripPressable(
      key: stripPartKey(slot.part, slot.index),
      label: label,
      lit: open,
      expanded: open,
      onPressed: () => strip._toggle(part, strip._rectOf(slot)),
      child: StripWords(horizontal: _horizontal, glyph: glyph, words: words),
    );
  }

  static IconData _batteryGlyph(BatteryStatus battery) {
    if (battery.charging) return Icons.battery_charging_full_outlined;
    const levels = [
      Icons.battery_0_bar_outlined,
      Icons.battery_1_bar_outlined,
      Icons.battery_2_bar_outlined,
      Icons.battery_3_bar_outlined,
      Icons.battery_4_bar_outlined,
      Icons.battery_5_bar_outlined,
      Icons.battery_6_bar_outlined,
      Icons.battery_full_outlined,
    ];
    final share = (battery.capacity ?? 0) / 100;
    return levels[math.min(levels.length - 1, (share * levels.length).floor())];
  }
}
