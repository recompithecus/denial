import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'strip_look.dart';

/// Something on the strip or in one of its menus that is pressed: its whole
/// box is the area to hit, and its state shows as the theme's pill inside.
class StripPressable extends StatefulWidget {
  const StripPressable({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.selected = false,
    this.lit = false,
    this.checked,
    this.expanded,
    this.focusNode,
  });

  /// What a screen reader says for it, in place of what it shows.
  final String label;

  /// Null draws it faint and takes no press.
  final VoidCallback? onPressed;
  final Widget child;

  /// Said to a screen reader, and lit: the active workspace.
  final bool selected;

  /// Lit only: its menu is open.
  final bool lit;
  final bool? checked;

  /// For a part with a menu: whether it is open.
  final bool? expanded;
  final FocusNode? focusNode;

  @override
  State<StripPressable> createState() => _StripPressableState();
}

class _StripPressableState extends State<StripPressable> {
  final ShellPressState _press = ShellPressState();
  bool _hovered = false;
  bool _focused = false;

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    final onPressed = widget.onPressed;
    final services = ShellServicesScope.of(context);
    _press.minimum = look.theme.tokens.motion.pressHold;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      selected: widget.selected ? true : null,
      checked: widget.checked,
      expanded: widget.expanded,
      label: widget.label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          enabled: onPressed != null,
          focusNode: widget.focusNode,
          mouseCursor: onPressed == null
              ? services.normalCursor
              : services.linkCursor,
          onShowHoverHighlight: (value) => setState(() => _hovered = value),
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                onPressed?.call();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: onPressed == null ? null : (_) => _press.down(),
            onTapUp: (_) => _press.up(),
            onTapCancel: _press.up,
            onTap: onPressed,
            child: ValueListenableBuilder(
              valueListenable: _press,
              builder: (context, pressed, child) => StripPill(
                pressed: pressed,
                selected: widget.selected || widget.lit,
                hovered: _hovered,
                focused: _focused,
                child: child!,
              ),
              child: Opacity(
                opacity: onPressed == null ? _faint : 1,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The design's `faint`: something that cannot be used now.
  static const double _faint = 0.5;
}

/// The highlight of a part or an option, a pill inside the area it takes.
class StripPill extends StatelessWidget {
  const StripPill({
    super.key,
    this.pressed = false,
    this.selected = false,
    this.hovered = false,
    this.focused = false,
    required this.child,
  });

  final bool pressed;
  final bool selected;
  final bool hovered;
  final bool focused;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    // At once, as a key's press: a selection does not travel.
    decoration:
        StripLook.of(context).highlight(
          pressed: pressed,
          selected: selected,
          hovered: hovered,
          focused: focused,
        ) ??
        const BoxDecoration(),
    child: child,
  );
}

/// What a part of the strip shows, along it: a glyph, a name in the third
/// ink, its values. Down a side it stands on end, each word as wide as fits.
class StripWords extends StatelessWidget {
  const StripWords({
    super.key,
    required this.horizontal,
    this.glyph,
    this.words = const [],
    this.steady = false,
  });

  final bool horizontal;
  final IconData? glyph;
  final List<StripWord> words;

  /// Words that change by the second start where they always do, whatever
  /// room the part keeps for longer ones.
  final bool steady;

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    Widget word(StripWord word) {
      final text = Text(
        word.text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textAlign: horizontal ? TextAlign.start : TextAlign.center,
        style: look.text.copyWith(
          color: word.quiet ? look.colors.textTertiary : null,
        ),
      );
      if (!horizontal) return FittedBox(fit: BoxFit.scaleDown, child: text);
      // Two flexible words would halve the room and cut the longer one.
      return word.trims ? Flexible(child: text) : text;
    }

    final padding = horizontal
        ? EdgeInsets.symmetric(horizontal: look.space.s)
        : EdgeInsets.symmetric(horizontal: look.space.xs);
    return Container(
      padding: padding,
      alignment: steady && horizontal
          ? AlignmentDirectional.centerStart
          : Alignment.center,
      child: Flex(
        direction: horizontal ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (glyph case final glyph?)
            ShellIcon(
              glyph,
              size: look.glyph,
              color: look.colors.textSecondary,
            ),
          for (final (i, w) in words.indexed) ...[
            if (horizontal && (i > 0 || glyph != null))
              SizedBox(width: look.gap),
            word(w),
          ],
        ],
      ),
    );
  }
}

/// One word of [StripWords].
class StripWord {
  const StripWord(this.text, {this.quiet = false, this.trims = false});

  final String text;

  /// The name of a value rather than the value.
  final bool quiet;

  /// The one word cut short where the part has less room than it needs.
  final bool trims;
}
