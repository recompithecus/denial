import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../../state/phone_desk.dart';
import 'display_detail_surface.dart';
import 'liquid_range_bar.dart';
import 'shade_live_scope.dart';
import 'shade_reference_geometry.dart';

/// The shade's brightness bar: the main output's backlight. A long press
/// opens the display dialog.
class BrightnessRangeBar extends LiveGatedConsumerWidget {
  const BrightnessRangeBar({super.key, this.active = true});

  final bool active;

  @override
  bool get isLive => active;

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
    final controller = ref.read(displayBrightnessProvider.notifier);
    return LiquidRangeBar(
      onLongPress: () {
        ref.read(hapticsServiceProvider).heavyClick();
        ref
            .read(shellPopupControllerProvider.notifier)
            .show(
              keyName: 'display-details',
              debugLabel: 'Display details',
              builder: (_, handle) =>
                  DisplayDetailSurface(part: part, onClose: handle.close),
            );
      },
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
