import 'package:denial_flutter_sdk/brightness.dart';
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../features/default_shell/panel_composition.dart';
import '../../state/phone_desk.dart';
import 'display_detail_surface.dart';
import 'liquid_range_bar.dart';
import 'shade_dialog_motion.dart';
import 'shade_live_scope.dart';
import 'shade_reference_geometry.dart';

class BrightnessRangeBar extends LiveGatedConsumerWidget {
  const BrightnessRangeBar({super.key});

  @override
  Widget buildLive(BuildContext context, WidgetRef ref) {
    final part = ShellPart.of(context);
    final output = ref.watch(
      sceneDisplayLayoutProvider(part).select((layout) => layout?.mainOutput),
    );
    final brightness = ref.watch(
      displayBrightnessProvider.select(
        (state) => state.levels[output?.monitorId],
      ),
    );
    // End the old gesture and discard per-bar plugin state on output loss.
    return _OutputBar(
      key: ValueKey((part, output?.monitorId, brightness != null)),
      output: output,
      brightness: brightness,
    );
  }
}

class _OutputBar extends LiveGatedConsumerWidget {
  const _OutputBar({
    required super.key,
    required this.output,
    required this.brightness,
  });

  final DisplayOutput? output;
  final double? brightness;

  @override
  Widget buildLive(BuildContext context, WidgetRef ref) {
    final part = ShellPart.of(context);
    final display = output;
    final level = brightness;
    final mapping = ref.watch(brightnessMappingProvider);
    final state = display == null || level == null
        ? null
        : validBrightnessMapping(
            mapping?.watch(context, ref, output: display, brightness: level),
          );
    final boundary = state?.boundary;
    final controller = ref.read(displayBrightnessProvider.notifier);
    void apply(double value, {required bool commit}) {
      if (!context.mounted || display == null) return;
      // An output can change between pointer events, before the next build.
      final main = ref.read(sceneDisplayLayoutProvider(part))?.mainOutput;
      if (main?.monitorId != display.monitorId) return;
      if (state != null) {
        (commit ? state.onChangeEnd : state.onChanged)(value);
      } else if (commit) {
        controller.commitLevel(display, value);
      } else {
        controller.setLevel(display, value);
      }
    }

    return LiquidRangeBar(
      key: ValueKey((state != null, boundary?.at)),
      onLongPress: () {
        ref.read(hapticsServiceProvider).heavyClick();
        showShadeDialog(
          ref,
          context,
          keyName: 'display-details',
          debugLabel: 'Display details',
          builder: (_, handle) =>
              DisplayDetailSurface(part: part, onClose: handle.close),
        );
      },
      iconScale: ShadeReferenceGeometry.tileIconScaleOf(context),
      icon: Icons.brightness_6_rounded,
      value: state?.value ?? level,
      trackColor: context.shellColors.brightnessTrack,
      detent: boundary == null
          ? null
          : LiquidBarDetent(at: boundary.at, belowIcon: boundary.belowIcon),
      readout: state?.readout,
      valueText: state?.valueText,
      onChanged: (value) => apply(value, commit: false),
      onChangeEnd: (value) => apply(value, commit: true),
    );
  }
}

BrightnessSliderState? validBrightnessMapping(BrightnessSliderState? state) {
  if (state == null || !(state.value >= 0 && state.value <= 1)) return null;
  final at = state.boundary?.at;
  if (at != null && !(at > 0 && at < 1)) return null;
  return state;
}
