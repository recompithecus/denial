import 'package:flutter/widgets.dart';
import 'package:motor/motor.dart' as motor;

import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/rendering.dart';

/// Slides a system bar by [away] while [hidden], and back when it shows
/// again, on a spring that keeps its speed when the request turns around
/// midway. Only the bar's layer moves; [builder] learns when the bar is
/// wholly out of sight, so it stops drawing there.
class SystemBarSlide extends StatefulWidget {
  const SystemBarSlide({
    super.key,
    required this.hidden,
    required this.away,
    required this.builder,
  });

  final bool hidden;

  /// Where the bar rests while [hidden], from where it shows.
  final Offset away;
  final Widget Function(BuildContext context, bool gone) builder;

  @override
  State<SystemBarSlide> createState() => _SystemBarSlideState();
}

class _SystemBarSlideState extends State<SystemBarSlide>
    with SingleTickerProviderStateMixin {
  /// 0 shown, 1 out of sight.
  late final motor.SingleMotionController _slide;
  final _translation = ValueNotifier(Offset.zero);
  late bool _gone = widget.hidden;

  @override
  void initState() {
    super.initState();
    _slide = motor.SingleMotionController(
      motion: ShellSprings.statusBar,
      vsync: this,
      initialValue: widget.hidden ? 1 : 0,
    )..addListener(_moved);
    _moved();
  }

  @override
  void didUpdateWidget(covariant SystemBarSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hidden != oldWidget.hidden) {
      _slide.animateTo(widget.hidden ? 1 : 0);
    }
    if (widget.away != oldWidget.away) _moved();
  }

  void _moved() {
    final value = unit(_slide.value);
    _translation.value = widget.away * value;
    final gone = value >= 1;
    if (gone != _gone && mounted) setState(() => _gone = gone);
  }

  @override
  void dispose() {
    _slide.dispose();
    _translation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTranslation(
      translation: _translation,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      child: widget.builder(context, _gone),
    );
  }
}
