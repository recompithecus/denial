import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'liquid_bar_steps.dart';
import 'liquid_range_bar.dart';
import 'shade_reference_geometry.dart';

Widget pluginRangeBar(
  ShellQuickTileRange range,
  QuickTileState state,
  VoidCallback? onLongPress,
) => Consumer(
  builder: (context, ref, _) {
    final count = range.stepCount;
    final step = range.watchStep(ref);
    final available = state.enabled && count > 0 && step != null;
    final iconScale = ShadeReferenceGeometry.tileIconScaleOf(context);
    final iconInset = LiquidRangeBar.iconInset(iconScale);
    return Semantics(
      label: state.title,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final steps = LiquidBarSteps.aroundIcon(
            count > 0 ? count : 1,
            height: constraints.maxHeight,
            iconInset: iconInset,
          );
          return LiquidRangeBar(
            icon: state.icon,
            iconScale: iconScale,
            trackColor: context.shellColors.brightnessTrack,
            steps: steps,
            least: steps.fill(0),
            value: available ? steps.fill(step) : null,
            valueText: steps.read,
            readout: steps.read,
            onChanged: (level) {
              if (available) range.setStep(ref, steps.index(level));
            },
            onChangeEnd: (_) {},
            onLongPress: onLongPress,
          );
        },
      ),
    );
  },
);
