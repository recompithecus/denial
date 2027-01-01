import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart' show ShellPressState;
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

/// Draws a readout that shows its own press: whether the finger is down on
/// it, and whether it opens an app at all.
typedef RecentsStatsActionBuilder = Widget Function(
  BuildContext context,
  bool pressed,
  bool opensApp,
);

/// The stats occupy only part of the dock slot. Keep the scrim tappable
/// outside the readout, but don't dismiss recents on an inert readout.
class RecentsStatsAction extends ConsumerStatefulWidget {
  const RecentsStatsAction({super.key, required this.child}) : builder = null;

  /// A readout that draws its own press, shown for at least the shell's
  /// shortest press, instead of shrinking as a whole.
  const RecentsStatsAction.builder({super.key, required this.builder})
    : child = null;

  final Widget? child;
  final RecentsStatsActionBuilder? builder;

  @override
  ConsumerState<RecentsStatsAction> createState() => _RecentsStatsActionState();
}

class _RecentsStatsActionState extends ConsumerState<RecentsStatsAction> {
  bool _down = false;

  /// With [RecentsStatsAction.builder]: the press as the readout shows it.
  final ShellPressState _pressed = ShellPressState();

  @override
  void initState() {
    super.initState();
    _pressed.addListener(_pressChanged);
  }

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  void _pressChanged() {
    if (mounted) setState(() {});
  }

  void _press(bool down) {
    if (widget.builder != null) {
      down ? _pressed.down() : _pressed.up();
    } else if (_down != down) {
      setState(() => _down = down);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = ref.watch(recentsStatsAppProvider);
    final builder = widget.builder;
    if (item == null) {
      return AbsorbPointer(
        child: builder?.call(context, false, false) ?? widget.child,
      );
    }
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
          child: builder != null
              ? builder(context, _pressed.value, true)
              : AnimatedScale(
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
