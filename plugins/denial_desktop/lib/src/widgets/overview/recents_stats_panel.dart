import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import 'recents_load_strip.dart';
import 'recents_stats_action.dart';
import 'recents_system_stats.dart';

part 'recents_stats_paint.dart';
part 'recents_stats_readouts.dart';

/// Minimal floating hardware telemetry bars shown in the mobile recents view
/// once recents has fully settled open.
///
/// Drawn directly over the dimmed recents scrim with no backing card. Polling
/// runs exclusively inside a background isolate while [active] is true and the
/// display is visible, stopping immediately on close.
class RecentsStatsPanel extends StatefulWidget {
  const RecentsStatsPanel({
    super.key,
    required this.active,
    required this.availableWidth,
    required this.availableHeight,
    this.sessionBuilder,
  });

  /// True only while recents is fully open, settled, and visible.
  final bool active;
  final double availableWidth;
  final double availableHeight;

  /// Optional test seam for injecting a custom [RecentsStatsSession].
  final RecentsStatsSession Function(
    void Function(RecentsSystemStats stats) onStats,
  )?
  sessionBuilder;

  /// Test seam for a panel the test does not build itself, such as the
  /// one recents places under its card; [sessionBuilder] comes first.
  @visibleForTesting
  static RecentsStatsSession Function(
    void Function(RecentsSystemStats stats) onStats,
  )?
  debugSessionBuilder;

  @override
  State<RecentsStatsPanel> createState() => _RecentsStatsPanelState();
}

class _RecentsStatsPanelState extends State<RecentsStatsPanel>
    with TickerProviderStateMixin {
  static const Duration _entranceDuration = Duration(milliseconds: 220);
  static const Duration _exitDuration = Duration(milliseconds: 120);
  static const Duration _sampleBlendDuration = Duration(milliseconds: 320);

  late final AnimationController _entrance;
  late final AnimationController _sampleBlend;
  late final CurvedAnimation _entranceCurve;
  late final CurvedAnimation _blendCurve;
  late final Listenable _paintAnimation;
  late final RecentsStatsSession _session;
  AppLifecycleListener? _lifecycleListener;

  RecentsSystemStats _previousStats = RecentsSystemStats.empty;
  RecentsSystemStats _currentStats = RecentsSystemStats.empty;
  bool _displayVisible = true;
  bool _reduceMotion = false;

  /// The theme glides a new sample from the last ([ShellRecentsTokens]).
  bool _blends = true;

  /// The theme draws the load as a strip of numbers.
  bool _strip = false;

  @override
  void initState() {
    super.initState();
    _entrance = MotionController(
      vsync: this,
      duration: Motion.scaled(_entranceDuration),
      reverseDuration: Motion.scaled(_exitDuration),
      value: 0,
    )..addStatusListener(_onEntranceStatus);
    _sampleBlend = MotionController(
      vsync: this,
      duration: Motion.scaled(_sampleBlendDuration),
      value: 1,
    );
    _entranceCurve = CurvedAnimation(
      parent: _entrance,
      curve: Motion.standard,
      reverseCurve: Curves.easeIn,
    );
    _blendCurve = CurvedAnimation(
      parent: _sampleBlend,
      curve: Curves.easeOutCubic,
    );
    _paintAnimation = Listenable.merge([_entranceCurve, _blendCurve]);
    _session =
        widget.sessionBuilder?.call(_onStats) ??
        RecentsStatsPanel.debugSessionBuilder?.call(_onStats) ??
        RecentsStatsSession(onStats: _onStats);
    _displayVisible = _isLifecycleVisible(
      WidgetsBinding.instance.lifecycleState,
    );
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (state) {
        final visible = _isLifecycleVisible(state);
        if (visible == _displayVisible) return;
        _displayVisible = visible;
        _syncSession();
      },
    );
    _syncActive(animate: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    final recents = ShellTheme.of(context).tokens.recents;
    _blends = recents.sampleBlend > Duration.zero;
    if (_blends) _sampleBlend.duration = Motion.scaled(recents.sampleBlend);
    _strip = recents.load == ShellRecentsLoad.strip;
  }

  @override
  void didUpdateWidget(covariant RecentsStatsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      _syncActive(animate: true);
    }
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    _session.dispose();
    _entrance.removeStatusListener(_onEntranceStatus);
    _entranceCurve.dispose();
    _blendCurve.dispose();
    _entrance.dispose();
    _sampleBlend.dispose();
    super.dispose();
  }

  static bool _isLifecycleVisible(AppLifecycleState? state) =>
      state == null ||
      state == AppLifecycleState.resumed ||
      state == AppLifecycleState.inactive;

  void _onEntranceStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && mounted) {
      setState(() {});
    }
  }

  void _syncActive({required bool animate}) {
    _syncSession();
    if (widget.active) {
      if (_reduceMotion || !animate) {
        _entrance.value = 1;
      } else {
        _entrance.forward();
      }
      setState(() {});
    } else {
      if (_reduceMotion || !animate) {
        _entrance.value = 0;
        setState(() {});
      } else {
        _entrance.reverse();
      }
    }
  }

  void _syncSession() {
    if (widget.active && _displayVisible) {
      if (!_session.running) {
        _previousStats = RecentsSystemStats.empty;
        _currentStats = RecentsSystemStats.empty;
        _session.start();
      }
    } else {
      _session.stop();
    }
  }

  void _onStats(RecentsSystemStats next) {
    if (!mounted || !widget.active) return;
    setState(() {
      _previousStats = _currentStats;
      _currentStats = next;
    });
    if (_reduceMotion || !_blends) {
      _sampleBlend.value = 1;
    } else {
      _sampleBlend.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active && _entrance.isDismissed) {
      return const SizedBox.shrink();
    }
    if (_strip) return _buildStrip(context);
    if (widget.availableWidth < 220 || widget.availableHeight < 36) {
      return const SizedBox.shrink();
    }

    final compactRow =
        widget.availableHeight < 88 || widget.availableWidth >= 680;
    final maxWidth = compactRow ? 660.0 : 380.0;
    final contentWidth = math.min(
      math.max(220.0, widget.availableWidth - 48.0),
      maxWidth,
    );

    return IgnorePointer(
      ignoring: !widget.active,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _paintAnimation,
          builder: (context, _) {
            final t = _entranceCurve.value.clamp(0.0, 1.0);
            if (t <= 0.0) return const SizedBox.shrink();
            final dy = (1.0 - t) * 6.0;
            final blend = _blendCurve.value;
            return Transform.translate(
              offset: Offset(0, dy),
              child: Center(
                child: RecentsStatsAction(
                  child: SizedBox(
                    width: contentWidth,
                    child: compactRow
                        ? _CompactStatsRow(
                            previous: _previousStats,
                            current: _currentStats,
                            blend: blend,
                            opacity: t,
                          )
                        : _MinimalStatsGrid(
                            previous: _previousStats,
                            current: _currentStats,
                            blend: blend,
                            opacity: t,
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// The load as one strip of numbers ([ShellRecentsLoad.strip]): the theme's
  /// small space under the card, centred, fading in with the panel.
  Widget _buildStrip(BuildContext context) {
    final space = ShellTheme.of(context).space(ShellDensity.touch);
    final gap = space.s - RecentsLoadStrip.slotGap(MediaQuery.sizeOf(context));
    return IgnorePointer(
      ignoring: !widget.active,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _entranceCurve,
          builder: (context, _) {
            final t = _entranceCurve.value.clamp(0.0, 1.0);
            if (t <= 0.0) return const SizedBox.shrink();
            return Opacity(
              opacity: t,
              child: Padding(
                padding: EdgeInsets.only(top: math.max(0.0, gap)),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: RecentsStatsAction.builder(
                    builder: (context, pressed, opensApp) => RecentsLoadStrip(
                      stats: _currentStats,
                      opensApp: opensApp,
                      pressed: pressed,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
