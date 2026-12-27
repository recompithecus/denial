import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../app_menu_actions.dart';
import '../app_menu_style.dart';

/// The message an app menu leaves, such as "Firefox hidden from home", at
/// the bottom of its parent, with Undo when it can be undone. It rises in,
/// stays four seconds, and sinks away; a new message replaces it.
class AppUndoBar extends StatefulWidget {
  const AppUndoBar({super.key, required this.undo});

  /// Cleared by the bar when its time is up.
  final ValueNotifier<AppUndo?> undo;

  @override
  State<AppUndoBar> createState() => _AppUndoBarState();
}

class _AppUndoBarState extends State<AppUndoBar>
    with SingleTickerProviderStateMixin {
  late final _show = AnimationController(
    vsync: this,
    duration: AppMenuStyle.undoIn,
    reverseDuration: AppMenuStyle.undoOut,
  );
  late final _curve = CurvedAnimation(
    parent: _show,
    curve: Motion.md3EmphasizedDecelerate,
    reverseCurve: Motion.md3EmphasizedAccelerate,
  );
  AppUndo? _shown;
  Timer? _timer;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    widget.undo.addListener(_changed);
    if (widget.undo.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _changed();
      });
    }
  }

  @override
  void didUpdateWidget(covariant AppUndoBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.undo != widget.undo) {
      oldWidget.undo.removeListener(_changed);
      widget.undo.addListener(_changed);
      _changed();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.undo.removeListener(_changed);
    _curve.dispose();
    _show.dispose();
    super.dispose();
  }

  void _changed() {
    final undo = widget.undo.value;
    _timer?.cancel();
    if (undo == null) {
      unawaited(_show.reverse());
      return;
    }
    setState(() => _shown = undo);
    _show.duration = _reduced ? Duration.zero : AppMenuStyle.undoIn;
    _show.reverseDuration = _reduced ? Duration.zero : AppMenuStyle.undoOut;
    unawaited(_show.forward());
    _timer = Timer(AppMenuStyle.undoShown, () {
      if (identical(widget.undo.value, undo)) widget.undo.value = null;
    });
  }

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _undo() {
    final undo = _shown?.onUndo;
    widget.undo.value = null;
    undo?.call();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) return const SizedBox.shrink();
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final radius = BorderRadius.circular(theme.notificationRadius);
    // The message in the theme's title size, regular; Undo, the one thing
    // to act on, in its medium weight and the accent.
    final style = DefaultTextStyle.of(context).style.copyWith(
      fontSize: theme.type(ShellDensity.touch).title.size,
      fontWeight: theme.tokens.type.regular,
      color: colors.textPrimary,
      decoration: TextDecoration.none,
    );
    final bar = DecoratedBox(
      decoration: ShellSurfaceDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.panelColor(colors.panelBackground),
            theme.panelColor(colors.panelBackgroundBottom),
          ],
        ),
        border: context.floatingBorder,
        boxShadow: context.floatingShadow(own: AppMenuStyle.undoShadow),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 26, end: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                shown.message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (shown.onUndo != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _pressed = true),
                onTapCancel: () => setState(() => _pressed = false),
                onTapUp: (_) => setState(() => _pressed = false),
                onTap: _undo,
                child: Container(
                  width: AppMenuStyle.undoButton.width,
                  height: AppMenuStyle.undoButton.height,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _pressed
                        ? colors.panelText.withValues(
                            alpha: theme.tokens.states.veil,
                          )
                        : null,
                    borderRadius: BorderRadius.circular(
                      theme.tokens.radii.nested(theme.notificationRadius),
                    ),
                  ),
                  child: Text(
                    context.l10n.homeAppMenuUndo,
                    style: style.copyWith(
                      color: theme.inkOn(theme.accentInk, [
                        colors.panelBackground,
                        if (_pressed)
                          colors.panelText.withValues(
                            alpha: theme.tokens.states.veil,
                          ),
                      ]),
                      fontWeight: theme.tokens.type.medium,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppMenuStyle.undoBarMargin,
          0,
          AppMenuStyle.undoBarMargin,
          AppMenuStyle.undoBarMargin + MediaQuery.paddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppMenuStyle.undoBarMaxWidth,
            minHeight: AppMenuStyle.undoBarHeight,
            maxHeight: AppMenuStyle.undoBarHeight,
          ),
          child: AnimatedBuilder(
            animation: _curve,
            builder: (context, child) => IgnorePointer(
              ignoring:
                  _show.status == AnimationStatus.reverse ||
                  _show.status == AnimationStatus.dismissed,
              child: Opacity(
                opacity: _curve.value.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, (1 - _curve.value) * 24),
                  child: child,
                ),
              ),
            ),
            child: Semantics(liveRegion: true, child: bar),
          ),
        ),
      ),
    );
  }
}
