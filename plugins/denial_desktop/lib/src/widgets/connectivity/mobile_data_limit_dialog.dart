import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../../state/mobile_quick_tile_layout.dart';
import '../shade/quick_settings_tiles.dart';
import '../shade/shade_reference_geometry.dart';
import 'mobile_connection_dialog.dart';
import 'mobile_data_usage.dart';

/// What "Add 1 GB" adds, in the decimal units the tile shows.
const mobileDataLimitStep = 1000 * 1000 * 1000;

/// Asked before mobile data the limit turned off goes on again: raise the
/// limit, lift it until the cycle ends, or leave data off. It closes by itself
/// once the cut-off is over, by whatever hand.
class MobileDataLimitDialog extends ConsumerWidget {
  const MobileDataLimitDialog({
    required this.onAdd,
    required this.onLift,
    required this.onClose,
    super.key,
  });

  final VoidCallback onAdd;
  final VoidCallback onLift;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(dataUsageProvider, (_, next) {
      if (next.value case final usage? when usage.state != DataUsageState.cut) {
        onClose();
      }
    });
    final usage =
        ref.watch(dataUsageProvider).value ?? const DataUsageSnapshot();
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    String amount(int bytes) => formatDataAmount(bytes, locale: locale);
    // As divergence counts it: above what is used, or above a higher limit.
    final raised =
        math.max(usage.total, usage.limitBytes) + mobileDataLimitStep;
    final end = usage.cycleEnd;
    final month = end == null ? null : shortMonth(l10n, end.month);
    void answer(VoidCallback act) {
      onClose();
      act();
    }

    return ShadeDialogFrame(
      height: null,
      builder: (context, constraints) {
        final grid = QuickSettingsGridMetrics.forWidth(
          constraints.maxWidth,
          ShadeReferenceGeometry.growthOf(context),
        );
        Widget choice(
          IconData icon,
          String label,
          String? detail,
          VoidCallback onTap, {
          bool emphasized = false,
        }) => SizedBox(
          height: grid.capsule,
          child: QuickTile(
            wide: true,
            isAction: true,
            active: emphasized,
            icon: icon,
            title: label,
            subtitle: detail,
            onTap: onTap,
          ),
        );
        final add = choice(
          Icons.add_rounded,
          l10n.mobileDataAddToLimit(amount(mobileDataLimitStep)),
          l10n.mobileDataAddToLimitDetail(amount(raised)),
          () => answer(onAdd),
          emphasized: true,
        );
        final lift = choice(
          Icons.signal_cellular_4_bar_rounded,
          end == null
              ? l10n.mobileDataNoLimitShort
              : l10n.mobileDataLiftLimit(month!, end.day),
          l10n.mobileDataLiftLimitDetail,
          () => answer(onLift),
        );
        final leave = choice(
          Icons.close_rounded,
          l10n.mobileDataLeaveOff,
          end == null ? null : l10n.mobileDataLeaveOffDetail(month!, end.day),
          onClose,
        );
        return QuickTileDialogGrid(
          geometry: grid,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: grid.gutter,
              children: [
                _question(context, amount(usage.limitBytes)),
                if (ShadeReferenceGeometry.columnsOf(context))
                  Row(
                    spacing: grid.gutter,
                    children: [
                      Expanded(child: add),
                      Expanded(child: lift),
                    ],
                  )
                else ...[
                  add,
                  lift,
                ],
                leave,
              ],
            ),
          ),
        );
      },
    );
  }

  /// Set as the shade's other question is, a Bluetooth pairing.
  Widget _question(BuildContext context, String limit) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(
              Icons.signal_cellular_off_rounded,
              size: 26,
              color: context.shellTheme.accent,
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  context.l10n.mobileDataCutTitle,
                  style: context.shellTokens.shade.title.copyWith(
                    color: context.shellColors.panelText,
                  ),
                ),
              ),
            ),
          ],
        ),
        Text(
          context.l10n.mobileDataCutBody(limit),
          style: context.shellTokens.type.touch.body.style.copyWith(
            color: context.shellColors.textSecondary,
            height: 1.35,
          ),
        ),
      ],
    ),
  );
}
