import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../../state/phone_desk.dart';
import 'display_detail_surface.dart';
import 'extra_dim_range.dart';
import 'liquid_range_bar.dart';
import 'shade_live_scope.dart';
import 'shade_reference_geometry.dart';

/// The shade's brightness bar: the main output's backlight and, with extra
/// dim on (`appearance.extraDim`) where the output can dim its picture,
/// software dimming below it on the same bar ([ExtraDimRange]). A long
/// press opens the display dialog, whose extra dim bar shows the same
/// level ([displaySoftwareDimmingProvider]).
class BrightnessRangeBar extends ConsumerStatefulWidget {
  const BrightnessRangeBar({super.key, this.active = true});

  final bool active;

  @override
  ConsumerState<BrightnessRangeBar> createState() => _BrightnessRangeBarState();
}

class _BrightnessRangeBarState extends ConsumerState<BrightnessRangeBar> {
  /// The bar's last value, while the levels deniald reports back for it
  /// are its own in whole percent: the bar keeps it instead of their
  /// rounding.
  double? _sent;

  /// The bar as last built, kept while the shade is offstage or the bar is
  /// not [BrightnessRangeBar.active], as [LiveGatedConsumerWidget] keeps
  /// its subtree.
  Widget? _frozen;

  void _openDisplayDialog(ShellPart part) {
    ref.read(hapticsServiceProvider).heavyClick();
    ref
        .read(shellPopupControllerProvider.notifier)
        .show(
          keyName: 'display-details',
          debugLabel: 'Display details',
          builder: (_, handle) =>
              DisplayDetailSurface(part: part, onClose: handle.close),
        );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || !ShadeLiveScope.of(context)) {
      return _frozen ?? const SizedBox.shrink();
    }
    return _frozen = _buildLive(context);
  }

  Widget _buildLive(BuildContext context) {
    final part = ShellPart.of(context);
    final output = ref.watch(
      sceneDisplayLayoutProvider(part).select((layout) => layout?.mainOutput),
    );
    final brightness = ref.watch(
      displayBrightnessProvider.select(
        (state) => state.levels[output?.monitorId],
      ),
    );
    final extraDim = ref.watch(
      shellSettingsProvider.select((settings) => settings.appearance.extraDim),
    );
    final dimming = extraDim
        ? ref.watch(
            displaySoftwareDimmingProvider.select(
              (state) => state.levels[output?.monitorId],
            ),
          )
        : null;
    final controller = ref.read(displayBrightnessProvider.notifier);
    if (output == null || brightness == null || dimming == null) {
      return LiquidRangeBar(
        onLongPress: () => _openDisplayDialog(part),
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
    final dimmer = ref.read(displaySoftwareDimmingProvider.notifier);
    final reported = ExtraDimLevels(backlight: brightness, dimming: dimming);
    final sent = _sent;
    final value = sent != null && ExtraDimRange.levels(sent).sameAs(reported)
        ? sent
        : ExtraDimRange.value(backlight: brightness, dimming: dimming);
    final l10n = context.l10n;
    void apply(double value, {required bool commit}) {
      _sent = value;
      final levels = ExtraDimRange.levels(value);
      if (commit) {
        dimmer.commitLevel(output, levels.dimming);
        controller.commitLevel(output, levels.backlight);
        return;
      }
      dimmer.setLevel(output, levels.dimming);
      // Below the stop the backlight rests at its floor: ask for it once.
      final backlight = ref.read(displayBrightnessProvider).levels;
      if (backlight[output.monitorId] != levels.backlight) {
        controller.setLevel(output, levels.backlight);
      }
    }

    return LiquidRangeBar(
      onLongPress: () => _openDisplayDialog(part),
      iconScale: ShadeReferenceGeometry.tileIconScaleOf(context),
      icon: Icons.brightness_6_rounded,
      value: value,
      trackColor: context.shellColors.brightnessTrack,
      detent: const LiquidBarDetent(
        at: ExtraDimRange.boundary,
        belowIcon: Icons.dark_mode_rounded,
      ),
      readout: ExtraDimRange.readout,
      valueText: (value) => value >= ExtraDimRange.boundary
          ? '${ExtraDimRange.readout(value)}%'
          : l10n.brightnessExtraDim(
              (ExtraDimRange.strength(value) * 100).round(),
            ),
      onChanged: (value) => apply(value, commit: false),
      onChangeEnd: (value) => apply(value, commit: true),
    );
  }
}
