import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../launcher/home_launch.dart';
import '../../state/recents_stats_action.dart';

/// Resolve only installed desktop entries, including apps inside folders.
final recentsStatsAppProvider = Provider.autoDispose<HomeGridItem?>((ref) {
  final action = ref.watch(
    shellSettingsProvider.select(
      (settings) => settings.plugins.values[recentsStatsOption],
    ),
  );
  return ref.watch(
    homeGridControllerProvider.select(
      (grid) => recentsStatsTarget<HomeGridItem>(
        action,
        grid.value?.apps ?? const [],
        (item) => item.app?.id,
      ),
    ),
  );
});

/// The stats occupy only part of the dock slot. Keep the scrim tappable
/// outside the readout, but don't dismiss recents on an inert readout.
class RecentsStatsAction extends ConsumerStatefulWidget {
  const RecentsStatsAction({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RecentsStatsAction> createState() => _RecentsStatsActionState();
}

class _RecentsStatsActionState extends ConsumerState<RecentsStatsAction> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final item = ref.watch(recentsStatsAppProvider);
    if (item == null) return AbsorbPointer(child: widget.child);
    return Semantics(
      button: true,
      label: item.app!.name,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: () {
            final box = context.findRenderObject()! as RenderBox;
            launchHomeApp(
              context,
              ref,
              item,
              box.localToGlobal(Offset.zero) & box.size,
            );
          },
          child: AnimatedScale(
            scale: _down ? 0.96 : 1,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Motion.pill,
            curve: Curves.easeOutCubic,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
