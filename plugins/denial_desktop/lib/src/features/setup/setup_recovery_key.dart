part of 'first_user_setup_layer.dart';

/// The page of the recovery key, which shows once and never again: all of it
/// on the screen, or all of it in one list that goes on with [showRest], a
/// screen at a time. It counts the groups that were on the screen, from the
/// first on and without leaving one out.
class _RecoveryKeyPage extends StatefulWidget {
  const _RecoveryKeyPage({
    required this.head,
    required this.digits,
    required this.alone,
    required this.onLook,
    super.key,
  });

  /// The picture, the title and what to do, above the key.
  final List<Widget> head;
  final String digits;

  /// Setup's own header has given its room to this page.
  final bool alone;

  /// Told after each look: whether every group has been [read], whether a line
  /// of digits only fits with the header's room ([alone]), and whether
  /// [showRest] goes [back] up.
  final void Function({
    required bool read,
    required bool alone,
    required bool back,
  })
  onLook;

  @override
  State<_RecoveryKeyPage> createState() => _RecoveryKeyPageState();
}

class _RecoveryKeyPageState extends State<_RecoveryKeyPage> {
  /// Between the head and the key, where nothing is cut.
  static const double _gap = 28;

  /// Above a line that comes to the top of the screen.
  static const double _air = 5;

  final _scroll = ScrollController();
  late final _groups = [for (final _ in widget.digits.split('-')) GlobalKey()];

  /// What [_gap] gives or takes, so that the screen ends in a line of digits
  /// and not between two, which would look like the end of the key.
  double _shift = 0;

  /// How many groups, from the first, have been whole on the screen. A count
  /// and not a place: another size or text puts them elsewhere.
  int _read = 0;

  /// On a screen lower than a line, how much of the next group has passed
  /// over it without a gap; and the size that is true for.
  double _passed = 0;
  (double, double)? _form;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(look);
    _lookNext();
  }

  @override
  void didUpdateWidget(_RecoveryKeyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.alone != widget.alone) _lookNext();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Once it is laid out.
  void _lookNext() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => look());

  /// Where the digits of group [index] are on the screen.
  ({double top, double bottom}) _place(int index) {
    final box = _groups[index].currentContext!.findRenderObject()! as RenderBox;
    final view = _scroll.position.context.notificationContext!
        .findRenderObject();
    final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
    return (top: top, bottom: top + box.size.height - _RecoveryKey.foot);
  }

  /// Counts what is on the screen now.
  void look() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final view = position.viewportDimension;
    final (:top, :bottom) = _place(0);
    if (position.pixels == 0) {
      // Under the last digits come the foot of their line and the island.
      final fits =
          position.extentAfter + _shift <=
          _RecoveryKey.inset + _RecoveryKey.foot;
      final (:up, :down) = _untilCut(top + _shift, bottom + _shift, view);
      final shift = fits
          ? 0.0
          : up < down && up <= _gap
          ? up
          : -down;
      if ((shift - _shift).abs() > 0.5) {
        setState(() => _shift = shift);
        _lookNext();
        return;
      }
    }
    final form = (view, bottom - top);
    if (form != _form) {
      _form = form;
      _passed = 0;
    }
    while (_read < _groups.length) {
      final place = _place(_read);
      if (!_seen(place, view)) break;
      _read++;
      // The one beside it has come as far.
      if (_read < _groups.length && _place(_read).top != place.top) _passed = 0;
    }
    final read = _read == _groups.length;
    widget.onLook(
      read: read,
      alone: view - (widget.alone ? _Header.room : 0) < bottom - top,
      back: !read && _next() < position.pixels,
    );
  }

  /// Whether the next group, at [place], has now been seen: it is whole on
  /// the screen, or where none can be, the last of it has passed.
  bool _seen(({double top, double bottom}) place, double view) {
    final (:top, :bottom) = place;
    if (top >= -0.5 && bottom <= view + 0.5) return true;
    // It could be whole, or the screen has jumped over some of it.
    if (view >= bottom - top || top + _passed < -0.5) return false;
    _passed = math.max(_passed, view - top);
    return _passed >= bottom - top;
  }

  /// How far the digits go up or down for the screen to end about halfway
  /// through a line, when one is at [top] to [bottom].
  static ({double up, double down}) _untilCut(
    double top,
    double bottom,
    double view,
  ) {
    if (view <= top) return (up: 0, down: 0);
    final line = bottom - top + _RecoveryKey.foot;
    final pitch = line + _RecoveryKey.gap;
    final low = line * 0.35, high = line * 0.65;
    final end = (view - top) % pitch;
    if (end >= low && end <= high) return (up: 0, down: 0);
    return (
      up: end < low ? low - end : low - end + pitch,
      down: end > high ? end - high : end - high + pitch,
    );
  }

  /// Where [showRest] goes: to the first group that has not been seen, which
  /// may be further up, by a screen at most and always by some.
  double _next() {
    final position = _scroll.position;
    final view = position.viewportDimension;
    final (:top, :bottom) = _place(_read);
    final height = bottom - top;
    double by;
    if (height > view) {
      // No line fits: on where the last screen ended.
      by = top + _passed;
    } else {
      final air = math.min(_air, view - height);
      final pitch = height + _RecoveryKey.foot + _RecoveryKey.gap;
      // The line before it stays, where there is room for both.
      final both = _read > 0 && air + pitch + height <= view;
      final to = top - air - (both ? pitch : 0);
      final (:up, :down) = _untilCut(top - to, bottom - to, view);
      final mayGoUp = up <= top - to, mayGoDown = bottom - to + down <= view;
      by = position.pixels + to >= position.maxScrollExtent
          ? to
          : mayGoUp && (up <= down || !mayGoDown)
          ? to + up
          : mayGoDown
          ? to - down
          : to;
    }
    if (by > view) {
      // A screen of words comes before it: none of them is passed over.
      final (up: _, :down) = _untilCut(top - view, bottom - view, view);
      by = down < view ? view - down : view;
    }
    return (position.pixels + by)
        .clamp(0.0, position.maxScrollExtent)
        .toDouble();
  }

  void showRest() {
    if (!_scroll.hasClients || _read == _groups.length) return;
    final position = _scroll.position;
    final to = _next();
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(to);
    } else {
      unawaited(
        position.animateTo(
          to,
          duration: Motion.cardSettle,
          curve: Motion.standard,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // A turned screen or another text size gives it other room.
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _lookNext();
        return false;
      },
      child: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...widget.head,
            SizedBox(height: _gap - _shift),
            _RecoveryKey(widget.digits, groups: _groups),
          ],
        ),
      ),
    );
  }
}

/// The recovery key's eight groups of six digits, two to a line where they
/// fit, on an island; never selectable, so no copy of it stays on the device.
class _RecoveryKey extends StatelessWidget {
  const _RecoveryKey(this.digits, {required this.groups});

  /// The digits to the island's top and bottom.
  static const double inset = 18;

  /// One line to the next.
  static const double gap = 10;

  /// The foot of a line, where a digit has nothing.
  static const double foot = 4;

  final String digits;

  /// Mark each group, in their order: where it is, and how tall.
  final List<GlobalKey> groups;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final texts = digits.split('-');
    final style = ShellText.base.copyWith(
      color: colors.textPrimary,
      fontSize: 24,
      fontWeight: context.nameWeight(FontWeight.w600),
      letterSpacing: 2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget group(int index) => FittedBox(
      key: groups[index],
      fit: BoxFit.scaleDown,
      child: Text(texts[index], softWrap: false, style: style),
    );
    return _Island(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: inset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var line = 0; line < texts.length; line += 2)
              Padding(
                padding: EdgeInsets.only(top: line == 0 ? 0 : gap),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 24,
                  runSpacing: gap,
                  children: [
                    for (
                      var index = line;
                      index < line + 2 && index < texts.length;
                      index++
                    )
                      group(index),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
