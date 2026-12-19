import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/default_shell/panel_composition.dart';
import 'status_glyphs.dart';

/// The status marks plugins contribute ([ShellStatusIndicator]), in the
/// composition's order, each followed by the gap between status groups.
/// Empty while no indicator shows.
class PluginStatusMarks extends ConsumerWidget {
  const PluginStatusMarks({super.key, this.color, this.scale = 1});

  final Color? color;
  final double scale;

  /// Material symbols draw in 20 of their 24 units; this sizes the symbol
  /// so its drawn part is as tall as the built-in marks.
  static const double _symbolExtent = 24 / 20;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = StatusRowMetrics(scale);
    final indicators = ref.watch(statusIndicatorsProvider);
    final marks = <Widget>[];
    for (final indicator in indicators) {
      final state = indicator.watch(context, ref);
      if (state == null) continue;
      marks
        ..add(
          Semantics(
            key: ValueKey(indicator.id),
            label: state.label,
            child: ExcludeSemantics(
              child: SizedBox.square(
                dimension: metrics.iconHeight,
                child: OverflowBox(
                  maxWidth: double.infinity,
                  maxHeight: double.infinity,
                  child: Icon(
                    state.icon,
                    size: metrics.iconHeight * _symbolExtent,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
        )
        ..add(SizedBox(width: metrics.groupGap));
    }
    if (marks.isEmpty) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: marks);
  }
}
