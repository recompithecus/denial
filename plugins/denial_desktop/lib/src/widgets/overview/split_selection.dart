import 'dart:math' as math;

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';

import '../../state/reference_shell_metrics.dart';
import 'overview_card_label.dart';

class SplitMenu extends StatelessWidget {
  const SplitMenu({
    super.key,
    required this.card,
    required this.cancel,
    required this.select,
  });
  final Rect card;
  final VoidCallback cancel;
  final VoidCallback select;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = math.min(212.0, box.maxWidth);
      final left = card.left.clamp(0.0, box.maxWidth - width);
      final top = card.top
          .clamp(0.0, math.max(0.0, box.maxHeight - 96.0))
          .toDouble();
      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(behavior: HitTestBehavior.opaque, onTap: cancel),
          Positioned(
            left: left,
            top: top,
            width: width,
            child: _Action(label: 'Split screen', action: select),
          ),
        ],
      );
    },
  );
}

class SplitSelection extends StatefulWidget {
  const SplitSelection({super.key, required this.window, required this.cancel});
  final DenialWindow window;
  final VoidCallback cancel;
  @override
  State<SplitSelection> createState() => _SplitSelectionState();
}

class _SplitSelectionState extends State<SplitSelection>
    with SingleTickerProviderStateMixin {
  late final _growth = AnimationController.unbounded(vsync: this);
  @override
  void initState() {
    super.initState();
    springTo(_growth, 1, spring: Motion.gentle);
  }

  @override
  void dispose() {
    _growth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth > box.maxHeight;
      const top = ReferenceShellMetrics.statusBarHeight;
      final colors = context.shellColors;
      return Stack(
        children: [
          Positioned(
            left: 16,
            top: wide ? top + 8 : top,
            right: wide ? null : 16,
            bottom: wide ? 24 : null,
            width: wide ? 72 : null,
            height: wide ? null : 72,
            child: ScaleTransition(
              scale: _growth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(
                    context.shellTheme.scaledRadius(16),
                  ),
                ),
                child: Center(
                  child: SizedBox.square(
                    dimension: 44,
                    child: SplitAppIcon(widget.window),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: wide ? 24 : 60,
            left: 16,
            right: 16,
            child: Center(
              child: FadeTransition(
                opacity: _growth,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 400),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  padding: const EdgeInsets.only(left: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          'Tap another app to use split screen',
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.textPrimary,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      _Action(label: 'Cancel', action: widget.cancel),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Action extends StatelessWidget {
  const _Action({required this.label, required this.action});
  final String label;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: action,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: context.shellColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: context.shellColors.textPrimary,
            fontSize: 15,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  );
}
