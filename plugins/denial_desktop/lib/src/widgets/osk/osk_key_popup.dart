part of 'shell_osk_panel.dart';

/// The cluster preset's name, in the switch's list and its label.
String oskClusterPresetName(ShellOskClusterPreset preset) => switch (preset) {
  ShellOskClusterPreset.dpad => 'D-pad',
  ShellOskClusterPreset.numpad => 'Number pad',
  ShellOskClusterPreset.editing => 'Editing',
};

/// What shows above a held key: its character, the accented letters a
/// long press offered, or the cluster presets the switch listed, with the
/// chosen one lit.
class _Bubble {
  const _Bubble(this.placed, [this.choices, this.selected = 0]) : list = false;

  /// The cluster presets by name, over the switch.
  const _Bubble.list(this.placed, List<String> this.choices, this.selected)
    : list = true;

  final OskPlacedKey placed;
  final List<String>? choices;
  final int selected;

  /// A list down from above the key, not a row of cells.
  final bool list;

  _Bubble choose(int index) => list
      ? _Bubble.list(placed, choices!, index)
      : _Bubble(placed, choices, index);
}

/// Where a bubble and its cells are, in the keys' coordinates.
class _BubbleShape {
  const _BubbleShape({
    required this.key,
    required this.head,
    required this.cell,
    required this.count,
    required this.glyph,
    this.vertical = false,
  });

  /// The key as it is drawn.
  final Rect key;

  /// The part above the key that shows the choices.
  final Rect head;
  final double cell;
  final int count;
  final double glyph;
  final bool vertical;

  /// The choice under [position].
  int choiceAt(Offset position) {
    final along = vertical
        ? position.dy - head.top - _listPadding
        : position.dx - head.left;
    return (along / cell).floor().clamp(0, count - 1);
  }
}

const _listPadding = 4.0;
const _listRow = 44.0;

/// The shape of [bubble] in a panel [width] wide: the refined balloon
/// joined to its key drawn [inset] in from its row, the deck's box, or the
/// preset list.
_BubbleShape _bubbleShape(
  _Bubble bubble, {
  required double width,
  required bool refined,
  required double inset,
}) {
  final rect = bubble.placed.rect;
  final key = Rect.fromLTRB(
    rect.left,
    rect.top + inset,
    rect.right,
    rect.bottom - inset,
  );
  final count = bubble.choices?.length ?? 1;
  double clampLeft(double left, double span) =>
      left.clamp(0.0, math.max(0.0, width - span)).toDouble();
  if (bubble.list) {
    final listWidth = math.max(156.0, key.width * 2.4);
    final height = _listRow * count + 2 * _listPadding;
    return _BubbleShape(
      key: key,
      head: Rect.fromLTWH(
        clampLeft(key.center.dx - listWidth / 2, listWidth),
        key.top - 6 - height,
        listWidth,
        height,
      ),
      cell: _listRow,
      count: count,
      glyph: 16,
      vertical: true,
    );
  }
  if (!refined) {
    final cell = math.max(rect.width + 12, 48.0);
    final height = rect.height * 1.15;
    return _BubbleShape(
      key: rect,
      head: Rect.fromLTWH(
        clampLeft(rect.center.dx - cell / 2, cell * count),
        rect.top - height - 6,
        cell * count,
        height,
      ),
      cell: cell,
      count: count,
      glyph: 37.5,
    );
  }
  final onKey = math.min(
    math.min(_RefinedLook.letterSize, key.height * _RefinedLook.letterShare),
    (key.width - 8) / 0.62,
  );
  final glyph = (onKey * 1.55).clamp(26.0, 42.0).toDouble();
  final spread = (key.width * 0.25).clamp(6.0, 12.0).toDouble();
  final cell = bubble.choices != null
      ? math.max(key.width + 4, glyph * 1.1)
      : math.max(key.width + 2 * spread, glyph * 1.25);
  final headHeight = glyph * 1.3;
  return _BubbleShape(
    key: key,
    head: Rect.fromLTWH(
      clampLeft(key.center.dx - cell / 2, cell * count),
      key.top - 4 - headHeight,
      cell * count,
      headHeight,
    ),
    cell: cell,
    count: count,
    glyph: glyph,
  );
}

/// Shows the panel's bubble. The refined balloon rises out of its key in
/// 80 ms and fades in 60 ms when the finger lifts; a finger that slides
/// on moves it at once.
class _KeyPopupLayer extends StatefulWidget {
  const _KeyPopupLayer({
    required this.popup,
    required this.capital,
    required this.width,
    required this.refined,
    required this.inset,
    required this.preset,
  });

  final ValueListenable<_Bubble?> popup;
  final bool capital;
  final double width;
  final bool refined;
  final double inset;
  final ShellOskClusterPreset preset;

  @override
  State<_KeyPopupLayer> createState() => _KeyPopupLayerState();
}

class _KeyPopupLayerState extends State<_KeyPopupLayer>
    with TickerProviderStateMixin {
  static const _enterDuration = Duration(milliseconds: 80);
  static const _exitDuration = Duration(milliseconds: 60);

  late final _enter = AnimationController(
    vsync: this,
    duration: _enterDuration,
    value: 1,
  );
  late final _exit = AnimationController(vsync: this, duration: _exitDuration);
  _Bubble? _bubble;

  @override
  void initState() {
    super.initState();
    _bubble = widget.popup.value;
    widget.popup.addListener(_changed);
  }

  @override
  void didUpdateWidget(_KeyPopupLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.popup != widget.popup) {
      oldWidget.popup.removeListener(_changed);
      widget.popup.addListener(_changed);
      _changed();
    }
  }

  @override
  void dispose() {
    widget.popup.removeListener(_changed);
    _enter.dispose();
    _exit.dispose();
    super.dispose();
  }

  bool get _animates =>
      widget.refined && !MediaQuery.disableAnimationsOf(context);

  void _changed() {
    final next = widget.popup.value;
    if (next == null) {
      if (_bubble == null) return;
      if (_animates && !_bubble!.list) {
        _exit.forward(from: 0).whenCompleteOrCancel(() {
          if (mounted && widget.popup.value == null && _exit.value == 1) {
            setState(() => _bubble = null);
          }
        });
      } else {
        setState(() => _bubble = null);
      }
      return;
    }
    final fresh = _bubble == null || _exit.isAnimating || _exit.value > 0;
    _exit.stop();
    _exit.value = 0;
    if (fresh && _animates && !next.list) {
      _enter.forward(from: 0);
    } else if (fresh) {
      _enter.value = 1;
    }
    setState(() => _bubble = next);
  }

  @override
  Widget build(BuildContext context) {
    final bubble = _bubble;
    if (bubble == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox());
    }
    final shape = _bubbleShape(
      bubble,
      width: widget.width,
      refined: widget.refined,
      inset: widget.inset,
    );
    if (bubble.list) {
      return _PresetList(bubble: bubble, shape: shape, active: widget.preset);
    }
    if (!widget.refined) {
      return _KeyPopup(bubble: bubble, shape: shape, capital: widget.capital);
    }
    return _Balloon(
      bubble: bubble,
      shape: shape,
      capital: widget.capital,
      enter: _enter,
      exit: _exit,
    );
  }
}

/// The labels a bubble shows: its key's character, or its choices.
List<String> _bubbleLabels(_Bubble bubble, bool capital) {
  final choices = bubble.choices;
  if (choices == null) {
    return [bubble.placed.spec.outputText(capital: capital)];
  }
  return [
    for (final choice in choices) capital ? choice.toUpperCase() : choice,
  ];
}

/// The deck's bubble: a box over the key.
class _KeyPopup extends StatelessWidget {
  const _KeyPopup({
    required this.bubble,
    required this.shape,
    required this.capital,
  });

  final _Bubble bubble;
  final _BubbleShape shape;
  final bool capital;

  @override
  Widget build(BuildContext context) {
    final choices = bubble.choices;
    final labels = _bubbleLabels(bubble, capital);
    final style = ShellText.cardTitle.copyWith(
      color: context.shellColors.panelText,
      fontSize: shape.glyph,
      fontWeight: FontWeight.w600,
      height: 1,
    );
    return Positioned.fromRect(
      rect: shape.head,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.shellColors.surfaceContainerHighest,
            borderRadius: context.shellTheme.borderRadius(14),
            border: Border.all(color: context.shellColors.hairline),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 12,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var index = 0; index < labels.length; index++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: choices != null && index == bubble.selected
                            ? context.shellTheme.accentPalette.container
                            : null,
                        borderRadius: context.shellTheme.borderRadius(10),
                      ),
                      child: Center(
                        child: Text(
                          labels[index],
                          softWrap: false,
                          style: choices != null && index == bubble.selected
                              ? style.copyWith(
                                  color: context
                                      .shellTheme
                                      .accentPalette
                                      .onContainer,
                                )
                              : style,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The refined bubble: one balloon from the key up to a wider head.
class _Balloon extends StatelessWidget {
  const _Balloon({
    required this.bubble,
    required this.shape,
    required this.capital,
    required this.enter,
    required this.exit,
  });

  final _Bubble bubble;
  final _BubbleShape shape;
  final bool capital;
  final Animation<double> enter;
  final Animation<double> exit;

  static const _curve = Cubic(0.2, 0, 0, 1);

  @override
  Widget build(BuildContext context) {
    final key = shape.key;
    final head = shape.head;
    final bounds = Rect.fromLTRB(
      math.min(head.left, key.left),
      head.top,
      math.max(head.right, key.right),
      key.bottom,
    );
    final local = key.shift(-bounds.topLeft);
    final localHead = head.shift(-bounds.topLeft);
    final fill = context.shellColors.surfaceContainerHighest.withValues(
      alpha: 1,
    );
    final labels = _bubbleLabels(bubble, capital);
    final style = ShellText.cardTitle.copyWith(
      color: context.shellColors.panelText,
      fontSize: shape.glyph,
      fontWeight: _RefinedLook.letterWeight,
      height: 1,
    );
    final headRow = Row(
      children: [
        for (var index = 0; index < labels.length; index++)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              decoration: BoxDecoration(
                color: bubble.choices != null && index == bubble.selected
                    ? context.shellColors.panelText.withValues(alpha: 0.16)
                    : null,
                borderRadius: context.shellTheme.borderRadius(6),
              ),
              alignment: Alignment.center,
              child: Text(labels[index], softWrap: false, style: style),
            ),
          ),
      ],
    );
    return Positioned.fromRect(
      rect: bounds,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: Listenable.merge([enter, exit]),
          builder: (context, _) {
            final t = _curve.transform(enter.value);
            return Opacity(
              opacity: 1 - exit.value,
              child: ClipRect(
                clipper: _RiseClipper(top: local.top * (1 - t)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _BalloonPainter(
                          key: local,
                          head: localHead,
                          color: fill,
                          keyRadius: math.min(
                            _RefinedLook.radius,
                            local.height / 4,
                          ),
                          headRadius: math.min(
                            _RefinedLook.radius * 1.7,
                            localHead.height / 3,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fromRect(
                      rect: localHead,
                      child: Opacity(
                        opacity: 0.4 + 0.6 * t,
                        child: Transform(
                          alignment: Alignment.bottomCenter,
                          transform:
                              Matrix4.translationValues(
                                0,
                                localHead.height * 0.35 * (1 - t),
                                0,
                              )..multiply(
                                Matrix4.diagonal3Values(
                                  0.6 + 0.4 * t,
                                  0.6 + 0.4 * t,
                                  1,
                                ),
                              ),
                          child: headRow,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Shows the balloon from [top] down; the shadow spills past the sides.
class _RiseClipper extends CustomClipper<Rect> {
  const _RiseClipper({required this.top});

  final double top;

  static const _spill = 16.0;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -_spill,
    top <= 0 ? -_spill : top,
    size.width + _spill,
    size.height + _spill,
  );

  @override
  bool shouldReclip(_RiseClipper oldClipper) => oldClipper.top != top;
}

/// The balloon: a head over the key, a neck, and a stem over the key.
class _BalloonPainter extends CustomPainter {
  const _BalloonPainter({
    required this.key,
    required this.head,
    required this.color,
    required this.keyRadius,
    required this.headRadius,
  });

  final Rect key;
  final Rect head;
  final Color color;
  final double keyRadius;
  final double headRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _balloonPath(key, head, keyRadius, headRadius);
    canvas.drawPath(
      path.shift(const Offset(0, 2)),
      Paint()
        ..color = ShellMediaColors.shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BalloonPainter oldDelegate) =>
      oldDelegate.key != key ||
      oldDelegate.head != head ||
      oldDelegate.color != color;
}

/// The balloon's outline around [key] and [head]: their corners [rk] and
/// [rh] round, and a neck that leaves the head near the key.
Path _balloonPath(Rect key, Rect head, double rk, double rh) {
  final neck = math.min(key.height * 0.4, 16.0);
  final spread = (key.width * 0.25).clamp(6.0, 12.0);
  final hb = head.bottom;
  final nl = math.max(head.left, key.left - spread);
  final nr = math.min(head.right, key.right + spread);
  final rightFlush = nr >= head.right - 0.5;
  final leftFlush = nl <= head.left + 0.5;
  final right = rightFlush ? Offset(head.right, hb - rh * 0.5) : Offset(nr, hb);
  final left = leftFlush ? Offset(head.left, hb - rh * 0.5) : Offset(nl, hb);
  final path = Path()
    ..moveTo(head.left + rh, head.top)
    ..lineTo(head.right - rh, head.top)
    ..quadraticBezierTo(head.right, head.top, head.right, head.top + rh);
  if (rightFlush) {
    path.lineTo(head.right, hb - rh * 0.5);
  } else {
    path
      ..lineTo(head.right, hb - rh)
      ..quadraticBezierTo(head.right, hb, head.right - rh, hb)
      ..lineTo(nr, hb);
  }
  path
    ..cubicTo(
      right.dx,
      right.dy + neck * 0.5,
      key.right,
      key.top + neck * 0.15,
      key.right,
      key.top + neck,
    )
    ..lineTo(key.right, key.bottom - rk)
    ..quadraticBezierTo(key.right, key.bottom, key.right - rk, key.bottom)
    ..lineTo(key.left + rk, key.bottom)
    ..quadraticBezierTo(key.left, key.bottom, key.left, key.bottom - rk)
    ..lineTo(key.left, key.top + neck)
    ..cubicTo(
      key.left,
      key.top + neck * 0.15,
      left.dx,
      left.dy + neck * 0.5,
      left.dx,
      left.dy,
    );
  if (!leftFlush) {
    path
      ..lineTo(head.left + rh, hb)
      ..quadraticBezierTo(head.left, hb, head.left, hb - rh);
  }
  path
    ..lineTo(head.left, head.top + rh)
    ..quadraticBezierTo(head.left, head.top, head.left + rh, head.top)
    ..close();
  return path;
}

/// The cluster presets by name over the switch, [active] checked and the
/// one under the finger lit.
class _PresetList extends StatelessWidget {
  const _PresetList({
    required this.bubble,
    required this.shape,
    required this.active,
  });

  final _Bubble bubble;
  final _BubbleShape shape;
  final ShellOskClusterPreset active;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final names = bubble.choices ?? const <String>[];
    final style = ShellText.cardTitle.copyWith(
      color: colors.panelText,
      fontSize: 16,
      fontWeight: _RefinedLook.labelWeight,
      height: 1,
    );
    return Positioned.fromRect(
      rect: shape.head,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.all(_listPadding),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 1),
            borderRadius: context.shellTheme.borderRadius(10),
            boxShadow: const [
              BoxShadow(
                color: ShellMediaColors.shadow,
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              for (var index = 0; index < names.length; index++)
                Container(
                  height: _listRow,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: index == bubble.selected
                        ? colors.panelText.withValues(alpha: 0.16)
                        : null,
                    borderRadius: context.shellTheme.borderRadius(6),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          names[index],
                          softWrap: false,
                          overflow: TextOverflow.fade,
                          style: style,
                        ),
                      ),
                      if (ShellOskClusterPreset.values[index] == active)
                        _Glyph(
                          _GlyphShape.check,
                          size: 18,
                          color: style.color!,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
