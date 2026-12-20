import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../state/osk_split.dart';
import '../state/reference_shell_controller.dart';
import '../state/reference_shell_metrics.dart';
import 'rotation_suggestion/rotation_glyph.dart';
import 'rotation_suggestion/rotation_suggestion_place.dart';
import 'rotation_suggestion/rotation_suggestion_style.dart';

/// The phone's rotate button. While rotation is locked and the phone is held
/// another way, a small round button shows in the corner at the bottom
/// right of the person holding it, for five seconds. A tap turns the screen
/// with Denial's own turn; the lock stays on and holds the new way.
///
/// It sits above the gesture layers so its hit area wins there, and so above
/// the lock screen too: it hides itself whenever the session is locked. Its
/// hit area is a [ShellInputRegion], so a touch on it reaches no app.
class MobileRotationSuggestion extends ConsumerWidget {
  const MobileRotationSuggestion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestion = ref.watch(rotationSuggestionProvider);
    final shell = ref.watch(
      referenceShellProvider.select(
        (state) => (
          covered: state.locked || state.lockLayerVisible,
          app: state.foregroundObjectId,
          keyboard: state.edgePanelVisible,
          shortcuts: state.oskShortcuts,
        ),
      ),
    );
    final keyboard = shell.keyboard
        ? ReferenceShellMetrics.edgePanelHeight(
            MediaQuery.sizeOf(context),
            shortcuts: shell.shortcuts,
            split: ref.watch(oskSplitProvider),
          )
        : 0.0;
    return RotationSuggestionOverlay(
      suggestion: suggestion,
      covered: shell.covered,
      app: shell.app,
      keyboard: keyboard,
      onHold: (offered) => unawaited(
        ref.read(rotationSuggestionProvider.notifier).hold(offered),
      ),
    );
  }
}

/// The button and its timing, from plain inputs.
class RotationSuggestionOverlay extends StatefulWidget {
  const RotationSuggestionOverlay({
    required this.suggestion,
    required this.covered,
    required this.app,
    required this.keyboard,
    required this.onHold,
    super.key,
  });

  /// What Denial offers now.
  final RotationSuggestion suggestion;

  /// The lock screen is up, or the session is locked: nothing shows.
  final bool covered;

  /// The app on screen; another one takes the offer away.
  final Object? app;

  /// The keyboard's height at the layout's bottom, 0 when closed.
  final double keyboard;

  /// A tap: hold the offered way.
  final ValueChanged<int> onHold;

  @override
  State<RotationSuggestionOverlay> createState() =>
      _RotationSuggestionOverlayState();
}

class _RotationSuggestionOverlayState extends State<RotationSuggestionOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _presence = AnimationController(vsync: this);
  late final AnimationController _glyph = AnimationController(
    vsync: this,
    value: 1,
  );
  final Stopwatch _pressClock = Stopwatch();
  Timer? _hideTimer;
  Timer? _pressTimer;

  /// The way the button offers; null while hidden.
  int? _offer;
  bool _leaving = false;
  bool _pressed = false;

  /// Tapped: the press stays until the turn takes the button away.
  bool _held = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final offered = widget.suggestion.offered;
    if (!widget.covered && offered != null) _show(offered);
  }

  @override
  void didUpdateWidget(RotationSuggestionOverlay old) {
    super.didUpdateWidget(old);
    final offered = widget.suggestion.offered;
    if (widget.covered) {
      _remove();
      return;
    }
    if (old.covered) {
      // Unlocked while the phone is held turned: offer it at once.
      if (offered != null) _show(offered);
      return;
    }
    if (widget.app != old.app) _remove();
    if (offered == old.suggestion.offered) return;
    if (offered != null) {
      _show(offered);
    } else if (_held) {
      // The turn's snapshot carries the pressed button away.
      _remove();
    } else {
      _fadeOut();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _pressTimer?.cancel();
    _presence.dispose();
    _glyph.dispose();
    super.dispose();
  }

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  ShellMotionScale get _motion => context.shellTokens.motion;

  // _show, _fadeOut and _remove change the state; a caller outside a build
  // wraps them in setState.

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(RotationSuggestionStyle.shownFor, () {
      if (mounted) setState(_fadeOut);
    });
  }

  void _show(int offer) {
    _pressTimer?.cancel();
    _startHideTimer();
    _offer = offer;
    _leaving = _pressed = _held = false;
    if (_reduced) {
      _presence.value = 1;
      _glyph.value = 1;
    } else {
      _presence.duration = _motion.quick;
      _presence.forward(from: 0);
      _glyph.duration = RotationSuggestionStyle.glyphTurn;
      _glyph.forward(from: 0);
    }
  }

  void _fadeOut() {
    _hideTimer?.cancel();
    if (_offer == null || _leaving) return;
    if (_reduced) {
      _remove();
      return;
    }
    _leaving = true;
    _presence.duration = _motion.quick;
    _presence.reverse().whenComplete(() {
      if (mounted && _leaving) setState(_remove);
    });
  }

  void _remove() {
    _hideTimer?.cancel();
    _pressTimer?.cancel();
    if (_offer == null) return;
    _presence.stop();
    _offer = null;
    _leaving = _pressed = _held = false;
  }

  void _pressDown() {
    if (_held || _leaving) return;
    _pressClock
      ..reset()
      ..start();
    setState(() => _pressed = true);
  }

  void _pressCancel() {
    if (_held) return;
    setState(() => _pressed = false);
  }

  /// The press shows at least the theme's press time before the turn.
  void _pressUp() {
    if (_held || _leaving || !_pressed) return;
    _held = true;
    final left = _motion.pressHold - _pressClock.elapsed;
    _pressTimer = Timer(left.isNegative ? Duration.zero : left, () {
      final offer = _offer;
      if (offer == null) return;
      // Hidden anyway if Denial no longer offers it by then.
      _startHideTimer();
      widget.onHold(offer);
    });
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    if (offer == null || widget.covered) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final space = theme.space(ShellDensity.touch);
    const hit = RotationSuggestionStyle.hit;
    final disc = RotationSuggestionStyle.glyph + 2 * space.s;
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final spot = placeInLayout(
            held: widget.suggestion.held,
            offered: offer,
            layout: constraints.biggest,
            disc: disc,
            edge: space.xl,
            keyboard: widget.keyboard,
          );
          return Stack(
            children: [
              Positioned(
                key: const ValueKey('rotation-suggestion'),
                left: spot.center.dx - hit / 2,
                top: spot.center.dy - hit / 2,
                width: hit,
                height: hit,
                // The whole hit area is the shell's: Denial gives a touch
                // there to the shell alone, never to the app below.
                child: ShellInputRegion(
                  debugLabel: 'Rotation suggestion',
                  child: Transform.rotate(
                    angle: spot.turn,
                    child: _button(context, spot, disc),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _button(BuildContext context, SuggestionPlace spot, double disc) {
    final theme = context.shellTheme;
    final colors = theme.colors;
    final l10n = context.l10n;
    final ink = _pressed ? colors.textPrimary : colors.textSecondary;
    return Semantics(
      button: true,
      label: spot.landscape
          ? l10n.rotationSuggestionLandscape
          : l10n.rotationSuggestionPortrait,
      onTap: () {
        _pressDown();
        _pressUp();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _pressDown(),
        onTapUp: (_) => _pressUp(),
        onTapCancel: _pressCancel,
        child: Center(
          child: AnimatedBuilder(
            animation: Listenable.merge([_presence, _glyph]),
            builder: (context, child) {
              final entering = Motion.md3EmphasizedDecelerate.transform(
                _presence.value,
              );
              return Opacity(
                opacity: _leaving ? _presence.value : entering,
                child: Transform.scale(
                  scale: _leaving ? 1 : 0.9 + 0.1 * entering,
                  child: child,
                ),
              );
            },
            child: _disc(theme, disc, ink, spot.sign),
          ),
        ),
      ),
    );
  }

  Widget _disc(ShellThemeData theme, double size, Color ink, int sign) {
    final colors = theme.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: theme.panelGradient(
          colors.panelBackground,
          colors.panelBackgroundBottom,
        ),
        border: Border.all(
          color: colors.hairline,
          width: theme.tokens.shade.border,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: RotationSuggestionStyle.shadowBlur,
            offset: RotationSuggestionStyle.shadowOffset,
          ),
        ],
      ),
      foregroundDecoration: _pressed
          ? BoxDecoration(
              shape: BoxShape.circle,
              color: colors.textPrimary.withValues(
                alpha: theme.tokens.states.veil,
              ),
            )
          : null,
      alignment: Alignment.center,
      child: AnimatedBuilder(
        animation: _glyph,
        builder: (context, glyph) => Transform.rotate(
          // The glyph turns into place the way the screen will turn.
          angle:
              -sign *
              (1 - Motion.md3Emphasized.transform(_glyph.value)) *
              (math.pi / 2),
          child: glyph,
        ),
        child: RotationGlyph(
          size: RotationSuggestionStyle.glyph,
          color: ink,
          sign: sign,
        ),
      ),
    );
  }
}
