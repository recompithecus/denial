import 'dart:math' as math;

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'recents_load_values.dart';
import 'recents_system_stats.dart';

/// The load as one strip of numbers ([ShellRecentsLoad.strip]): each name
/// in the tertiary ink and its value in the primary ink, one body step,
/// tabular figures, no surface.
///
/// Each item is padded half the touch unit on each side, so neighbours'
/// words are one unit apart; the strip is its lines plus one unit above,
/// between and below them. It is as wide as its widest values, so it keeps
/// its place and width as the values change, and lays out in two rows of
/// two when one row does not fit. A chevron ends it when it opens an app.
class RecentsLoadStrip extends StatelessWidget {
  const RecentsLoadStrip({
    super.key,
    required this.stats,
    required this.opensApp,
    this.pressed = false,
  });

  final RecentsSystemStats stats;

  /// The strip opens an app: a chevron ends it.
  final bool opensApp;

  /// The finger is down on it: the strip shows its extent as a tier-1 pill.
  final bool pressed;

  /// The gap [_RecentsStatsDockSlot] (app_deck_layer.dart) leaves between
  /// the card and the top of the slot it gives the load: 6 turned, 8
  /// upright. The strip adds the rest of the theme's small space below it.
  static double slotGap(Size screen) => screen.width > screen.height ? 6 : 8;

  /// The strip's least distance from the sides of a [width] wide slot: the
  /// touch unit, or the small space under 400 (the edge yields before the
  /// strip wraps).
  static double edge(BuildContext context, double width) {
    final space = ShellTheme.of(context).space(ShellDensity.touch);
    return width < 400 ? space.s : space.m;
  }

  /// The rows the strip takes in [width]: one, or two of two.
  static int rowsFor(
    BuildContext context,
    double width, {
    required bool opensApp,
    required bool gpuClock,
  }) {
    final m = _Metrics.of(context, gpuClock: gpuClock);
    return m.oneRowWidth(opensApp: opensApp) <= width ? 1 : 2;
  }

  /// The strip's height for [rows].
  static double heightFor(BuildContext context, int rows) {
    final m = _Metrics.of(context, gpuClock: false);
    return rows * m.line + (rows + 1) * m.space.m;
  }

  @override
  Widget build(BuildContext context) {
    final m = _Metrics.of(context, gpuClock: recentsShowsGpuClock(stats));
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final recents = theme.tokens.recents;
    final values = recentsLoadValues(stats);
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = edge(context, constraints.maxWidth);
        final oneRow =
            m.oneRowWidth(opensApp: opensApp) <=
            constraints.maxWidth - 2 * side;
        final column = m.widestItem;
        Widget item(RecentsLoadValue v) => Padding(
          padding: EdgeInsets.symmetric(horizontal: m.space.s),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${v.name} ',
                  style: TextStyle(color: colors.textTertiary),
                ),
                TextSpan(
                  text: v.value,
                  style: TextStyle(
                    color: v.bad ? recents.bad : colors.textPrimary,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            softWrap: false,
            style: m.text,
          ),
        );
        final rows = oneRow
            ? [values]
            : [values.sublist(0, 2), values.sublist(2)];
        final body = SizedBox(
          width: oneRow ? m.itemsWidth : 2 * column,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) SizedBox(height: m.space.m),
                Row(
                  children: [
                    for (final v in row)
                      oneRow
                          ? item(v)
                          : SizedBox(width: column, child: item(v)),
                  ],
                ),
              ],
            ],
          ),
        );
        final strip = DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: pressed
                ? theme.surface(ShellSurfaceTier.tier1)
                : const Color(0x00000000),
          ),
          // The unit above and below belongs to the numbers; the chevron
          // centres on them and adds no height.
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(vertical: m.space.m),
                child: body,
              ),
              if (opensApp)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: m.space.s),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: recents.chevron,
                    color: colors.textTertiary,
                  ),
                ),
            ],
          ),
        );
        // Narrower than two rows: the readout shrinks rather than clip.
        // Kept off the sides without padding: a tap beside the strip stays
        // the scrim's.
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.max(0.0, constraints.maxWidth - 2 * side),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: strip,
          ),
        );
      },
    );
  }
}

/// The strip's sizes, from the theme's touch body step and unit.
class _Metrics {
  _Metrics._(this.space, this.text, this.line, this.chevron, this.items);

  factory _Metrics.of(BuildContext context, {required bool gpuClock}) {
    final theme = ShellTheme.of(context);
    final space = theme.space(ShellDensity.touch);
    // As Text draws it: the ambient style, then the body step.
    final text = DefaultTextStyle.of(context).style
        .merge(theme.type(ShellDensity.touch).body.style)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final scaler =
        MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
    double width(String s) {
      final painter = TextPainter(
        text: TextSpan(text: s, style: text),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    return _Metrics._(
      space,
      text,
      scaler.scale(text.fontSize ?? 14) * (text.height ?? 1.2),
      theme.tokens.recents.chevron,
      [
        for (final candidates in recentsLoadWidest(gpuClock: gpuClock))
          candidates.map(width).reduce(math.max) + space.m,
      ],
    );
  }

  final ShellSpace space;
  final TextStyle text;

  /// One line of the body step.
  final double line;
  final double chevron;

  /// Each number at its widest, its padding included.
  final List<double> items;

  /// The widest any one number can be, its padding included.
  double get widestItem => items.reduce(math.max);

  /// The four numbers side by side at their widest.
  double get itemsWidth => items.reduce((a, b) => a + b);

  /// One row: the four numbers and the chevron.
  double oneRowWidth({required bool opensApp}) =>
      itemsWidth + (opensApp ? chevron + space.m : 0);
}
