part of 'first_user_setup_layer.dart';

/// The page of the recovery key, which shows once and never again, in one
/// list that goes on with [showRest]. It counts the groups that were on the
/// screen, from the first on and without leaving one out.
class _RecoveryKeyPage extends StatefulWidget {
  const _RecoveryKeyPage({
    required this.head,
    required this.digits,
    required this.onLook,
    super.key,
  });

  /// The picture, the title and what to do, above the key.
  final Widget head;
  final String digits;

  /// Told after a frame: whether every group has been [read], and whether
  /// [showRest] goes [back] up.
  final void Function({required bool read, required bool back}) onLook;

  @override
  State<_RecoveryKeyPage> createState() => _RecoveryKeyPageState();
}

class _RecoveryKeyPageState extends State<_RecoveryKeyPage> {
  /// Between the head and the key.
  static const double _space = 28;

  final _scroll = ScrollController();
  late final _keys = [for (final _ in widget.digits.split('-')) GlobalKey()];

  /// [_space], or what makes the screen end halfway through a line of digits:
  /// an end between two would look like the end of the key.
  double _gap = _space;

  /// How many groups, from the first, have been whole on the screen. A count
  /// and not a place: another size or text puts them elsewhere.
  int _read = 0;

  /// For a screen lower than a line: how far down all of the list has been on
  /// it, at the size in [_form].
  double _until = 0;
  (double, double)? _form;

  /// A step has not been on the screen yet.
  bool _stepped = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_lookNext);
    _lookNext();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Only what a frame has painted counts.
  void _lookNext() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => _look())
    ..ensureVisualUpdate();

  /// Where the digits of group [index] are in the list.
  ({double top, double bottom, double pitch}) _place(int index) {
    final box = _keys[index].currentContext!.findRenderObject()! as RenderBox;
    final position = _scroll.position;
    final view = position.context.notificationContext!.findRenderObject();
    final top =
        position.pixels + box.localToGlobal(Offset.zero, ancestor: view).dy;
    return (
      top: top,
      bottom: top + box.size.height - _RecoveryKey.foot,
      pitch: box.size.height + _RecoveryKey.gap,
    );
  }

  void _look() {
    if (!mounted) return;
    _stepped = false;
    final position = _scroll.position;
    final from = position.pixels, view = position.viewportDimension;
    final (:top, :bottom, :pitch) = _place(0);
    final moved = _gap - _space;
    final fits =
        position.maxScrollExtent - moved <=
        _RecoveryKey.inset + _RecoveryKey.foot;
    final gap = fits || view <= top - moved
        ? _space
        : (_space + view - ((top + bottom) / 2 - moved)) % pitch;
    if ((gap - _gap).abs() > 0.5) {
      setState(() => _gap = gap);
      return _lookNext();
    }
    // The page may still be fading in.
    final fade = context.findAncestorWidgetOfExactType<FadeTransition>();
    if (fade != null && fade.opacity.value < 1) return _lookNext();

    if (_form != (view, pitch)) {
      _form = (view, pitch);
      _until = 0;
    }
    if (_read < _keys.length &&
        from <= math.max(_until, _place(_read).top) + 0.5) {
      _until = math.max(_until, from + view);
    }
    while (_read < _keys.length) {
      final (:top, :bottom, pitch: _) = _place(_read);
      final whole = top >= from - 0.5 && bottom <= from + view + 0.5;
      if (!whole && (view >= bottom - top || _until + 0.5 < bottom)) break;
      _read++;
    }
    final read = _read == _keys.length;
    widget.onLook(read: read, back: !read && _next() < from);
  }

  /// Where [showRest] goes: to the first group nobody has seen, which may be
  /// further up, and down by a screen at most.
  double _next() {
    final position = _scroll.position;
    final view = position.viewportDimension;
    final (:top, :bottom, :pitch) = _place(_read);
    final height = bottom - top;
    var to = view < height
        ? math.max(top, _until)
        : top - math.min(5, view - height);
    // The line before it stays, where there is room for it.
    if (_read > 0 && view >= 3 * pitch) to -= pitch;
    to = math.min(to, position.pixels + view);
    if (to < position.maxScrollExtent && view >= 2 * pitch) {
      // This screen ends halfway through a line too.
      to -= (to + view - (top + bottom) / 2) % pitch;
    }
    return to.clamp(0.0, position.maxScrollExtent).toDouble();
  }

  /// One step for each frame: the next one starts from what this one showed.
  void showRest() {
    if (_stepped || _read == _keys.length) return;
    _stepped = true;
    _lookNext();
    final to = _next();
    if (MediaQuery.disableAnimationsOf(context)) return _scroll.jumpTo(to);
    unawaited(
      _scroll.animateTo(
        to,
        duration: Motion.cardSettle,
        curve: Motion.standard,
      ),
    );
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
            widget.head,
            SizedBox(height: _gap),
            _RecoveryKey(widget.digits, keys: _keys),
          ],
        ),
      ),
    );
  }
}
