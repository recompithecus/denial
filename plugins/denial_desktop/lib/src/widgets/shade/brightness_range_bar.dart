import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';

import '../../state/phone_desk.dart';
import 'liquid_range_bar.dart';
import 'shade_reference_geometry.dart';

/// The shade's brightness bar: the main output's backlight.
class BrightnessRangeBar extends ConsumerWidget {
  const BrightnessRangeBar({super.key, this.active = true});

  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!active) {
      return const SizedBox.shrink();
    }
    final output = ref.watch(
      sceneDisplayLayoutProvider(
        ShellPart.of(context),
      ).select((layout) => layout?.mainOutput),
    );
    final brightness = ref.watch(
      displayBrightnessProvider.select(
        (state) => state.levels[output?.monitorId],
      ),
    );
    final controller = ref.read(displayBrightnessProvider.notifier);
    return LiquidRangeBar(
      iconScale: ShadeReferenceGeometry.tileIconScaleOf(context),
      icon: Icons.brightness_6_rounded,
      value: brightness,
      trackColor: context.shellColors.brightnessTrack,
      onChanged: (value) {
        if (output != null) controller.setLevel(output, value);
      },
      onChangeEnd: (value) {
        if (output != null) controller.commitLevel(output, value);
      },
    );
  }
}
