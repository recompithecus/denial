import 'dart:math' as math;

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/motion.dart' show Motion, springTo;
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';

import '../state/phone_split.dart';
import '../state/phone_split_layout.dart';
import 'overview/overview_card_label.dart';

/// One full-size child for the primary stage, the deck and the flight home.
/// Only the primary stage has an interactive divider.
class PhoneSplitStage extends StatefulWidget {
  const PhoneSplitStage({
    super.key,
    required this.windows,
    this.resizeApps = false,
    this.keyboard = 0,
    this.lowerFocused = false,
    this.onSettle,
    this.onLeave,
  });
  final SplitWindows windows;
  final bool resizeApps;
  final double keyboard;
  final bool lowerFocused;
  final ValueChanged<PhoneSplit>? onSettle;
  final ValueChanged<int>? onLeave;

  @override
  State<PhoneSplitStage> createState() => _PhoneSplitStageState();
}

class _PhoneSplitStageState extends State<PhoneSplitStage>
    with TickerProviderStateMixin {
  late final _drag = AnimationController.unbounded(vsync: this);
  late final _swap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final _keyboard = AnimationController.unbounded(
    vsync: this,
    value: widget.keyboard,
  );
  bool _pressed = false;
  bool _moving = false;
  bool _swapping = false;
  PhoneSplit get pair => widget.windows.pair;

  @override
  void didUpdateWidget(PhoneSplitStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.keyboard != widget.keyboard) {
      springTo(_keyboard, widget.keyboard, tolerance: Motion.pixelTolerance);
    }
    if (oldWidget.windows.pair != pair || widget.keyboard != 0) {
      _drag.stop();
      _swap.stop();
      _moving = _pressed = _swapping = false;
    }
  }

  @override
  void dispose() {
    _drag.dispose();
    _swap.dispose();
    _keyboard.dispose();
    super.dispose();
  }

  void _start(PhoneSplitLayout panes) {
    _drag.value = panes.position;
    setState(() => _moving = true);
  }

  void _end(SplitAxis axis, double velocity, {bool cancel = false}) {
    if (!_moving) return;
    final target = cancel
        ? axis.position(pair.share)
        : axis.release(_drag.value, velocity);
    void finish() {
      if (!mounted) return;
      if (target < 0 || target >= axis.length) {
        widget.onLeave?.call(target < 0 ? pair.second : pair.first);
      } else {
        widget.onSettle?.call(pair.resize(axis.share(target)));
      }
      setState(() => _moving = false);
    }

    if (MediaQuery.disableAnimationsOf(context)) return finish();
    springTo(
      _drag,
      target,
      velocity: velocity,
      spring: Motion.snappy,
      tolerance: Motion.pixelTolerance,
    ).then((_) => finish());
  }

  void _exchange() {
    if (_moving || _swapping) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.onSettle?.call(pair.swap());
      return;
    }
    setState(() => _swapping = true);
    _swap.forward(from: 0).then((_) {
      if (!mounted) return;
      widget.onSettle?.call(pair.swap());
      setState(() => _swapping = false);
    });
  }

  Rect _frame(Rect start, Rect end) {
    if (!_swapping) return start;
    final t = _swap.value;
    const crossing = Interval(.166, 1, curve: Cubic(.45, 0, .5, 1));
    final inset =
        14 *
        Curves.easeOut.transform((t / .166).clamp(0, 1)) *
        (1 - crossing.transform(t));
    return Rect.lerp(start, end, crossing.transform(t))!.deflate(inset);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      return AnimatedBuilder(
        animation: Listenable.merge([_drag, _swap, _keyboard]),
        builder: (context, _) {
          final panes = PhoneSplitLayout(
            size,
            pair,
            keyboard: _keyboard.value,
            lowerFocused: widget.lowerFocused,
            drag: _moving
                ? _drag.value.clamp(-SplitAxis.divider, size.longestSide)
                : null,
          );
          final axis = panes.axis;
          final first = _frame(panes.first, panes.second);
          final second = _frame(panes.second, panes.first);
          return Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: context.shellColors.background),
              if (!first.isEmpty)
                _pane(first, widget.windows.first, true, panes),
              if (!second.isEmpty)
                _pane(second, widget.windows.second, false, panes),
              if (!_swapping) _handle(panes),
              if (!_swapping &&
                  widget.onSettle != null &&
                  widget.keyboard == 0 &&
                  !panes.hit.isEmpty)
                Positioned.fromRect(
                  rect: panes.hit,
                  child: Semantics(
                    button: true,
                    label: 'Swap apps',
                    onTap: _exchange,
                    child: Listener(
                      onPointerDown: (_) => setState(() => _pressed = true),
                      onPointerUp: (_) => setState(() => _pressed = false),
                      onPointerCancel: (_) => setState(() => _pressed = false),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onDoubleTap: _exchange,
                        onPanStart: (_) => _start(panes),
                        onPanUpdate: (event) => _drag.value += axis.across
                            ? event.delta.dx
                            : event.delta.dy,
                        onPanEnd: (event) => _end(
                          axis,
                          axis.across
                              ? event.velocity.pixelsPerSecond.dx
                              : event.velocity.pixelsPerSecond.dy,
                        ),
                        onPanCancel: () => _end(axis, 0, cancel: true),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    },
  );

  Widget _pane(
    Rect frame,
    DenialWindow window,
    bool first,
    PhoneSplitLayout panes,
  ) {
    final axis = panes.axis;
    final dismiss = first
        ? (axis.first - panes.position) / (axis.first + SplitAxis.divider)
        : (panes.position - axis.last) / (axis.length - axis.last);
    final dim = _moving
        ? .85 * dismiss.clamp(0.0, 1.0)
        : widget.lowerFocused == first
        ? .3 * (_keyboard.value / math.max(widget.keyboard, 1)).clamp(0, 1)
        : 0.0;
    final radius = Radius.circular(context.shellTheme.scaledRadius(16));
    final inner = axis.across
        ? BorderRadius.horizontal(
            left: first ? Radius.zero : radius,
            right: first ? radius : Radius.zero,
          )
        : BorderRadius.vertical(
            top: first ? Radius.zero : radius,
            bottom: first ? radius : Radius.zero,
          );
    return Positioned.fromRect(
      key: ValueKey(window.objectId),
      rect: frame,
      child: ClipRRect(
        borderRadius: inner,
        child: Stack(
          fit: StackFit.expand,
          children: [
            WindowContentRect(
              window: window,
              fitWidth: widget.resizeApps && window.keyboardInset,
              active: widget.onSettle != null,
            ),
            AnimatedOpacity(
              opacity: _moving ? 1 : 0,
              duration: Duration(milliseconds: _moving ? 150 : 300),
              curve: Curves.easeOutCubic,
              child: ColoredBox(
                color: context.shellColors.surfaceContainerHigh,
                child: Center(
                  child: SizedBox.square(
                    dimension: 64,
                    child: SplitAppIcon(window),
                  ),
                ),
              ),
            ),
            if (dim > 0) ColoredBox(color: Color.fromRGBO(0, 0, 0, dim)),
          ],
        ),
      ),
    );
  }

  Widget _handle(PhoneSplitLayout panes) {
    final wide = panes.axis.across;
    final long = _pressed ? 48.0 : 40.0;
    final short = _pressed ? 6.0 : 4.0;
    return Positioned.fromRect(
      rect: panes.divider,
      child: Center(
        child: AnimatedContainer(
          duration: Duration(milliseconds: _pressed ? 150 : 200),
          curve: Curves.easeOut,
          width: wide ? short : long,
          height: wide ? long : short,
          decoration: BoxDecoration(
            color: context.shellColors.textSecondary,
            borderRadius: BorderRadius.circular(short),
          ),
        ),
      ),
    );
  }
}
