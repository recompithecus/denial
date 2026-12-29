import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/theme_engine.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import '../../state/phone_desk.dart';
import '../../state/reference_shell_controller.dart';
import '../screenshot_preview/recording_time.dart';

/// The recording pill's sizes, in logical pixels.
abstract final class RecordingPillMetrics {
  /// Whether the status strip shows the pill while the screen is recorded.
  ///
  /// The pill is part of the shell's picture, so it is in the recording:
  /// deniald captures an output's finished buffer and cannot leave one
  /// shell element out (docs/SCREEN_CAPTURE.md, "What is in a recording").
  /// With this off the strip keeps its clock and only the shade's tile and
  /// Power plus Volume Up stop a recording.
  static const bool shownWhileRecording = true;

  /// What is drawn.
  static const double height = 28;
  static const double horizontalPadding = 10;
  static const double stopSquare = 10;
  static const double stopSquareRadius = 2;
  static const double gap = 6;
  static const double fontSize = 13;

  /// What is pressed: a finger's target, larger than the pill.
  static const double target = 48;

  /// The destructive fill of docs/MOBILE_APP_MATERIALS.md: the pill is the
  /// privacy signal and the stop control, the one filled thing in the
  /// strip. The shell's tokens have no name for it yet.
  static const Color fill = Color(0xffd2453b);
  static const Color ink = ShellMediaColors.contrastLight;

  /// The pill arrives over APPEAR and leaves over VANISH
  /// (docs/LIQUID_MOTION.md).
  static const Duration appear = Duration(milliseconds: 240);
  static const Duration vanish = Duration(milliseconds: 150);
  static const double restScale = 0.35;

  /// How long the pill stays once a theme engine starts to draw the top of
  /// the screen: the island shows its place for four seconds first.
  static const Duration handOver = Duration(milliseconds: 4500);
}

/// Whether what a theme engine draws at the top of the screen has been there
/// long enough to show a recording. Mix's island first shows where it sits
/// ([RecordingPillMetrics.handOver]) when it is turned on.
final _topSettledProvider = NotifierProvider<_TopSettled, bool>(
  _TopSettled.new,
  dependencies: [shellLookProvider],
);

class _TopSettled extends Notifier<bool> {
  bool? _drawn;

  @override
  bool build() {
    final before = _drawn;
    final drawn = ref.watch(
      shellLookProvider.select(
        (look) => look.of(ShellPieces.topOverlay) != null,
      ),
    );
    _drawn = drawn;
    if (!drawn || before != false) return drawn;
    final settles = Timer(RecordingPillMetrics.handOver, () => state = true);
    ref.onDispose(settles.cancel);
    return false;
  }
}

/// Whether the status strip shows the pill in the clock's place now: while
/// the screen is recorded, unless a theme engine draws the top of the screen
/// (Mix's island), which has a mark of its own. The lock screen covers that
/// drawing, and a desk shows it in one part only, so the pill is there then.
bool _pillShown(BuildContext context, WidgetRef ref) {
  final recording = ref.watch(
    screenRecordingProvider.select((state) => state.recording),
  );
  final settled = ref.watch(_topSettledProvider);
  final drawn = ShellPieceSlot.drawn(ref, ShellPieces.topOverlay) && settled;
  final here = showsTransientOverlay(context, ref);
  final locked = ref.watch(
    referenceShellProvider.select((state) => state.lockLayerVisible),
  );
  return RecordingPillMetrics.shownWhileRecording &&
      recording &&
      (!drawn || !here || locked);
}

/// The status strip's clock, out of sight while the pill has its place.
class RecordingPillClock extends ConsumerWidget {
  const RecordingPillClock({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recording = _pillShown(context, ref);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedOpacity(
      opacity: recording ? 0 : 1,
      duration: reduced
          ? Duration.zero
          : recording
          ? RecordingPillMetrics.vanish
          : RecordingPillMetrics.appear,
      child: child,
    );
  }
}

/// The recording pill in the clock's place while the screen is recorded,
/// and nothing otherwise. It fills the strip's height: a tap anywhere in
/// its target, [RecordingPillMetrics.target] wide at least, stops the
/// recording. [centerY] is where the strip's row is centred, from the
/// target's top.
class RecordingPillSlot extends ConsumerStatefulWidget {
  const RecordingPillSlot({required this.centerY, super.key});

  final double centerY;

  @override
  ConsumerState<RecordingPillSlot> createState() => _RecordingPillSlotState();
}

class _RecordingPillSlotState extends ConsumerState<RecordingPillSlot> {
  late bool _wasRecording = ref.read(screenRecordingProvider).recording;

  @override
  Widget build(BuildContext context) {
    final recording = _pillShown(context, ref);
    final running = ref.watch(
      screenRecordingProvider.select((state) => state.recording),
    );
    // It takes over from another mark at once: a recording always has one.
    final reduced =
        MediaQuery.disableAnimationsOf(context) || running && _wasRecording;
    _wasRecording = running;
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : RecordingPillMetrics.appear,
      reverseDuration: reduced ? Duration.zero : RecordingPillMetrics.vanish,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.topStart,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        // easeOutBack overshoots 1, which an opacity cannot.
        opacity: animation.drive(_unitRange),
        child: ScaleTransition(
          scale: animation.drive(
            Tween<double>(begin: RecordingPillMetrics.restScale, end: 1),
          ),
          alignment: AlignmentDirectional.centerStart.resolve(
            Directionality.of(context),
          ),
          child: child,
        ),
      ),
      child: recording
          ? _RecordingPillTarget(key: _pillKey, centerY: widget.centerY)
          : const SizedBox.shrink(key: _restKey),
    );
  }

  static const _pillKey = ValueKey<String>('recording-pill');
  static const _restKey = ValueKey<String>('recording-pill-rest');
  static final Animatable<double> _unitRange = _UnitRange();
}

class _UnitRange extends Animatable<double> {
  @override
  double transform(double t) => t.clamp(0.0, 1.0);
}

class _RecordingPillTarget extends ConsumerWidget {
  const _RecordingPillTarget({required this.centerY, super.key});

  final double centerY;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ShellInputRegion(
      debugLabel: 'Recording pill',
      child: Semantics(
        button: true,
        label: context.l10n.recordingPillStop,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => ref.read(screenRecordingProvider.notifier).toggle(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: RecordingPillMetrics.target,
              minHeight: RecordingPillMetrics.target,
            ),
            child: Padding(
              // The pill's centre on the row's, wherever the target starts.
              padding: EdgeInsets.only(
                top: (centerY - RecordingPillMetrics.height / 2).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: const Align(
                alignment: AlignmentDirectional.topStart,
                widthFactor: 1,
                child: RecordingPill(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What is drawn: the red pill with a stop square and the elapsed time.
/// The counting time shows it is live; nothing blinks.
class RecordingPill extends ConsumerStatefulWidget {
  const RecordingPill({super.key});

  @override
  ConsumerState<RecordingPill> createState() => _RecordingPillState();
}

class _RecordingPillState extends ConsumerState<RecordingPill> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final startedAt = ref.watch(
      screenRecordingProvider.select((state) => state.startedAt),
    );
    final elapsed = startedAt == null
        ? Duration.zero
        : DateTime.now().difference(startedAt);
    return Container(
      height: RecordingPillMetrics.height,
      padding: const EdgeInsets.symmetric(
        horizontal: RecordingPillMetrics.horizontalPadding,
      ),
      decoration: const ShapeDecoration(
        color: RecordingPillMetrics.fill,
        shape: StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: RecordingPillMetrics.stopSquare,
            height: RecordingPillMetrics.stopSquare,
            decoration: BoxDecoration(
              color: RecordingPillMetrics.ink,
              borderRadius: BorderRadius.circular(
                RecordingPillMetrics.stopSquareRadius,
              ),
            ),
          ),
          const SizedBox(width: RecordingPillMetrics.gap),
          Text(
            recordingTimeLabel(elapsed),
            maxLines: 1,
            style: context.textRoles.statusClock.copyWith(
              fontSize: RecordingPillMetrics.fontSize,
              color: RecordingPillMetrics.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
