import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart' show ShellText;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A word where a cross was, when the theme closes with words
/// ([ShellClosingTokens.words]): "Clear", "Clear all", "Hide" or "Done", in
/// the theme's closing text, on a touch target of at least
/// [ShellClosingTokens.minExtent] whatever the text's size. [scale] is the
/// surface's visual scale (the shade's [MobileUiMetrics.visual]).
///
/// It takes its tap as the finger lifts, so a card that opens on a tap (the
/// lock screen's, which asks for the PIN) does not take it first.
class ShellClosingWord extends StatelessWidget {
  const ShellClosingWord({
    required this.text,
    required this.onPressed,
    super.key,
    this.hint,
    this.scale = 1,
    this.start = false,
  });

  final String text;
  final VoidCallback onPressed;

  /// What the word does, for the screen reader, beside the word itself.
  final String? hint;
  final double scale;

  /// The word sits at its target's start, so a word that begins a line
  /// lines up with the text above it; the target keeps its least width.
  final bool start;

  @override
  Widget build(BuildContext context) {
    final tokens = context.shellTokens.closing;
    final extent = tokens.minExtent * scale;
    final colors = context.shellColors;
    return Semantics(
      // A node of its own, also in a card that does nothing itself.
      container: true,
      button: true,
      label: text,
      hint: hint,
      excludeSemantics: true,
      onTap: onPressed,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed();
              return null;
            },
          ),
        },
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _LiftTap: GestureRecognizerFactoryWithHandlers<_LiftTap>(
              _LiftTap.new,
              (recognizer) => recognizer.onTap = onPressed,
            ),
          },
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: extent, minHeight: extent),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              alignment: start
                  ? AlignmentDirectional.centerStart
                  : Alignment.center,
              child: Text(
                text,
                maxLines: 1,
                softWrap: false,
                style: ShellText.base.copyWith(
                  color: tokens.secondaryInk
                      ? colors.textSecondary
                      : colors.textPrimary,
                  fontSize: tokens.fontSize,
                  fontWeight: tokens.weight,
                  height: 1.25,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A dialog's close: the surface's own cross, [mark], under Denial; the
/// word "Done" where the theme closes with words. [label] is what the cross
/// said to the screen reader; the word keeps it as its hint.
class ShellCloseControl extends StatelessWidget {
  const ShellCloseControl({
    required this.label,
    required this.onPressed,
    required this.mark,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final Widget mark;

  @override
  Widget build(BuildContext context) {
    if (!context.shellTokens.closing.words) return mark;
    return ShellClosingWord(
      text: context.l10n.homeEditorDone,
      hint: label,
      onPressed: onPressed,
    );
  }
}

class _LiftTap extends TapGestureRecognizer {
  @override
  void handlePrimaryPointer(PointerEvent event) {
    super.handlePrimaryPointer(event);
    if (event is PointerUpEvent) resolve(GestureDisposition.accepted);
  }
}
