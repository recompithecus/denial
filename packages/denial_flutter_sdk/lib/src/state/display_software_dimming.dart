import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/display_layout.dart';
import '../platform/denial_bridge.dart';
import '../services/brightness_service.dart';
import 'display_brightness_model.dart';
import 'display_layout.dart';
import 'notifier_lifecycle.dart';

/// Each output's scanout-time software dimming, as a `[0.01, 1.0]` fraction
/// where 1 is none. An output without a usable gamma LUT has no level.
///
/// It reconciles reads, local edits and deniald's reports as
/// [displayBrightnessProvider] does for the backlight; deniald reports every
/// level the shell or Settings sets, and its own (`extra_dim.rs`).
final displaySoftwareDimmingProvider =
    NotifierProvider<DisplaySoftwareDimmingController, DisplayBrightnessState>(
      DisplaySoftwareDimmingController.new,
    );

class DisplaySoftwareDimmingController extends Notifier<DisplayBrightnessState>
    with NotifierLifecycle<DisplayBrightnessState> {
  static const Duration _commitInterval = Duration(milliseconds: 90);

  final Map<int, Timer> _commitTimers = <int, Timer>{};
  late BrightnessService _service;
  late DisplayBrightnessModel _model;

  @override
  DisplayBrightnessState build() {
    _service = ref.watch(brightnessServiceProvider);
    final outputs = List<DisplayOutput>.unmodifiable(
      ref.watch(displayLayoutProvider)?.outputs ?? const <DisplayOutput>[],
    );
    _model = DisplayBrightnessModel(outputs.map((output) => output.monitorId));
    final generation = beginBuildGeneration();
    cancelOnDispose(
      _service.softwareDimmingStates.listen(
        (update) => _handleNativeUpdate(update, generation),
      ),
    );
    ref.onDispose(() {
      for (final timer in _commitTimers.values) {
        timer.cancel();
      }
      _commitTimers.clear();
    });
    scheduleMicrotask(() {
      if (isBuildGenerationActive(generation)) {
        for (final output in outputs) {
          unawaited(_refreshOutput(output, generation));
        }
      }
    });
    return _model.state;
  }

  /// Shows [value] at once; deniald gets it at most every 90 ms.
  void setLevel(DisplayOutput output, double value) {
    if (!_recordLevel(output, value)) return;
    _commitTimers[output.monitorId] ??= Timer(
      _commitInterval,
      () => _flush(output),
    );
  }

  /// Sends [value] now, unless deniald already has it.
  void commitLevel(DisplayOutput output, double value) {
    final changed = _recordLevel(output, value);
    final pending = _commitTimers.remove(output.monitorId)?..cancel();
    if (changed || pending != null) _flush(output);
  }

  /// Whether the output has a level to change, and [value] changes it.
  bool _recordLevel(DisplayOutput output, double value) {
    final level = state.levels[output.monitorId];
    if (level == null || level == value) return false;
    final next = _model.setLevel(output.monitorId, value);
    if (!identical(state, next)) state = next;
    return true;
  }

  void _flush(DisplayOutput output) {
    _commitTimers.remove(output.monitorId)?.cancel();
    final level = state.levels[output.monitorId];
    if (level == null) return;
    _service.applySoftwareDimming((level * 100).round(), output);
  }

  Future<void> _refreshOutput(DisplayOutput output, int generation) async {
    final model = _model;
    final token = model.beginRead(output.monitorId);
    if (token == null) return;
    double? level;
    try {
      level = await _service.readSoftwareDimming(output);
    } on Object {
      // An output that cannot be read still finishes loading, levelless.
    }
    if (!isBuildGenerationActive(generation)) return;
    final next = model.completeRead(output.monitorId, token, level);
    if (!identical(state, next)) state = next;
  }

  void _handleNativeUpdate(DenialSoftwareDimmingState update, int generation) {
    // An unsupported output's read finishes through its future, levelless.
    if (!isBuildGenerationActive(generation) || !update.supported) return;
    final next = _model.nativeLevel(
      update.monitorId,
      update.level,
      completesRead: update.completesRead,
    );
    if (!identical(state, next)) state = next;
  }
}
