part of 'first_user_setup_layer.dart';

/// The page of the recovery key, which shows once and never again: all of it
/// on the screen, or all of it in one list that goes on with [showRest],
/// until its last digits have been seen.
class _RecoveryKeyPage extends StatefulWidget {
  const _RecoveryKeyPage({
    required this.head,
    required this.digits,
    required this.onUnread,
    super.key,
  });

  /// The picture, the title and what to do, above the key.
  final List<Widget> head;
  final String digits;

  /// Told true when the key does not fit, and false once its end was seen.
  final ValueChanged<bool> onUnread;

  @override
  State<_RecoveryKeyPage> createState() => _RecoveryKeyPageState();
}

class _RecoveryKeyPageState extends State<_RecoveryKeyPage> {
  /// Between the head and the key, where nothing is cut.
  static const double _gap = 28;

  final _scroll = ScrollController();
  final _first = GlobalKey();

  /// What [_gap] gives or takes, so that the screen ends in a line of digits
  /// and not between two, which would look like the end of the key.
  double _shift = 0;
  bool _unread = false;
  bool _seen = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Whether digits are under the screen's end: under the last ones come the
  /// foot of their line, where a digit has nothing, and the island's edge.
  bool _more(double below) => below > _RecoveryKey.inset + 4;

  void _look() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels == 0) {
      final (:top, :line, :view) = _place();
      final shift = _more(position.extentAfter + _shift)
          ? _untilCut(top + _shift, line, view, upTo: _gap)
          : 0.0;
      if ((shift - _shift).abs() > 0.5) {
        setState(() => _shift = shift);
        // Looked at again once it is laid out so.
        return;
      }
    }
    if (!_more(position.extentAfter)) _seen = true;
    if (_unread == !_seen) return;
    _unread = !_seen;
    widget.onUnread(_unread);
  }

  /// Where the first line of digits is on the screen, how tall a line is,
  /// and how tall the screen.
  ({double top, double line, double view}) _place() {
    final first = _first.currentContext!.findRenderObject()! as RenderBox;
    final view =
        _scroll.position.context.notificationContext!.findRenderObject()!
            as RenderBox;
    return (
      top: first.localToGlobal(Offset.zero, ancestor: view).dy,
      line: first.size.height,
      view: view.size.height,
    );
  }

  /// How far the digits go up, or with less than 0 down, for the screen to
  /// end about halfway through a line, the nearest one, when the first is at
  /// [top]; [upTo] is the most they go up.
  static double _untilCut(
    double top,
    double line,
    double view, {
    double upTo = 0,
  }) {
    if (view <= top) return 0;
    final pitch = line + _RecoveryKey.gap;
    final low = line * 0.35, high = line * 0.65;
    final end = (view - top) % pitch;
    if (end >= low && end <= high) return 0;
    final up = end < low ? low - end : low - end + pitch;
    final down = end > high ? end - high : end - high + pitch;
    return up < down && up <= upTo ? up : -down;
  }

  /// Goes on until the line that was cut is the first on the screen, or to
  /// the end where that is less.
  void showRest() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final (:top, :line, :view) = _place();
    final pitch = line + _RecoveryKey.gap;
    final cut = ((view - top) / pitch).floor();
    var by = math.max(pitch, top + cut * pitch - 5);
    if (position.pixels + by < position.maxScrollExtent) {
      // Still not the end: this screen ends in a line again.
      by += _untilCut(top - by, line, view);
    }
    final to = math.min(position.pixels + by, position.maxScrollExtent);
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
        WidgetsBinding.instance.addPostFrameCallback((_) => _look());
        return false;
      },
      child: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...widget.head,
            SizedBox(height: _gap - _shift),
            _RecoveryKey(widget.digits, first: _first),
          ],
        ),
      ),
    );
  }
}

/// The recovery key's eight groups of six digits, two to a line where they
/// fit, on an island; never selectable, so no copy of it stays on the device.
class _RecoveryKey extends StatelessWidget {
  const _RecoveryKey(this.digits, {required this.first});

  /// The digits to the island's top and bottom.
  static const double inset = 18;

  /// One line to the next.
  static const double gap = 10;

  final String digits;

  /// Marks the first group: where its line is, and how tall, tells the rest.
  final GlobalKey first;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final groups = digits.split('-');
    final style = ShellText.base.copyWith(
      color: colors.textPrimary,
      fontSize: 24,
      fontWeight: context.nameWeight(FontWeight.w600),
      letterSpacing: 2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget group(int index) => FittedBox(
      key: index == 0 ? first : null,
      fit: BoxFit.scaleDown,
      child: Text(groups[index], softWrap: false, style: style),
    );
    return _Island(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: inset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var line = 0; line < groups.length; line += 2)
              Padding(
                padding: EdgeInsets.only(top: line == 0 ? 0 : gap),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 24,
                  runSpacing: gap,
                  children: [
                    for (
                      var index = line;
                      index < line + 2 && index < groups.length;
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
