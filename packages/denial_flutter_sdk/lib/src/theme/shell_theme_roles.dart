import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:flutter/widgets.dart';

import 'shell_accent_rule.dart' show ShellMark, shellInkOn;
import 'shell_component_tokens.dart';
import 'shell_state_style.dart';
import 'shell_theme.dart';
import 'shell_type_scale.dart';
import 'tokens.dart' show ShellMediaColors;

/// What the accent, a line and a weight stand for, by role. Denial draws all
/// of these in the accent, each with its hairline and in its own heavy
/// weights. A theme without [ShellStateStyle.accentFills] keeps the accent
/// for what is on ([onMark]); without [ShellStateStyle.inFlowOutlines] a row
/// has no line; and one with weights of its own sets them by role.
///
/// A widget takes its colour from here, not from [accent]: a test holds
/// [accent] to a named list of things that are on. The filled roles of
/// [accentPalette] (its container, subtle, selection and the inks on them)
/// follow the theme by themselves.
extension ShellThemeRoles on ShellThemeData {
  bool get _fills => tokens.states.accentFills;

  /// The one mark of a thing that is on: a switch's track, the glyph of a
  /// tile or a connection. Never a selection, a focus, a level or a button.
  Color get onMark => accent;

  /// What stands on [onMark]: a switch's knob.
  Color get onMarkInk => accentPalette.onPrimary;

  /// What stands on the colour of what is dangerous, on a panel: white, as
  /// Denial has it, where that can be read ([shellInkOn]).
  Color get onBad => shellInkOn(ShellMediaColors.contrastLight, [
    panelColor(colors.panelBackground),
    colors.performanceBad,
  ]);

  /// What is dangerous, written on [tint] of its own colour over [surface]:
  /// in that colour where it can be read ([shellInkOn]).
  Color badOnTint(double tint, Color surface) => shellInkOn(
    colors.performanceBad,
    [surface, colors.performanceBad.withValues(alpha: tint)],
  );

  /// A glyph, a spinner or a word that Denial tints and that is not on.
  Color get tint => _fills ? accentInk : colors.textSecondary;

  /// The line round what has the keyboard's focus, or is the one chosen.
  Color get focusLine => _fills ? accentInk : colors.textSecondary;

  /// A text field's cursor.
  Color get caret => _fills ? accentInk : colors.panelText;

  /// The ink of the one chosen among several: the workspace in view.
  Color get chosenInk => _fills ? accentInk : colors.panelText;

  /// Denial's accent at [share] over a surface, to tint it; nothing in a
  /// theme that keeps its surfaces neutral.
  Color wash(double share) =>
      _fills ? accent.withValues(alpha: share) : const Color(0x00000000);

  /// The line round [action], where in-flow things have lines at all.
  Color get actionLine => _fills ? accent : const Color(0x00000000);

  /// The fill of the one button that a surface is there for, and its ink.
  Color get action => _fills ? accent : _tier2;
  Color get onAction => _fills ? accentPalette.onPrimary : colors.panelText;

  /// The filled part of a slider, and what is written on it.
  Color get level => _fills ? accent : colors.textSecondary;
  Color get onLevel => _fills ? accentPalette.onPrimary : _ground;

  /// The filled part of a meter: a bar that only shows a level.
  Color get meter => _fills ? accent : colors.panelText;

  Color get _tier2 => surface(ShellSurfaceTier.tier2);
  Color get _ground => colors.panelBackground.withValues(alpha: 1);

  /// The line round a card, a row or a button in flow: [own], or the soft
  /// hairline. [focused] shows [focusLine] whatever the theme does with
  /// outlines. A line that is not drawn keeps its width, so that nothing
  /// moves when the focus comes.
  BoxBorder flowBorder({bool focused = false, Color? own, double width = 1}) =>
      Border.fromBorderSide(flowSide(focused: focused, own: own, width: width));

  BorderSide flowSide({bool focused = false, Color? own, double width = 1}) =>
      BorderSide(
        color: focused ? focusLine : own ?? colors.hairlineSoft,
        width: width,
        // None, not a clear colour: there is nothing to record or draw.
        style: focused || tokens.states.inFlowOutlines
            ? BorderStyle.solid
            : BorderStyle.none,
      );

  /// The weight of a name you act on, and of everything else: [own] as
  /// Denial has it, until a theme sets its own two.
  FontWeight nameWeight(FontWeight own) =>
      _ownWeights ? own : tokens.type.medium;
  FontWeight textWeight(FontWeight own) =>
      _ownWeights ? own : tokens.type.regular;

  bool get _ownWeights =>
      tokens.type.medium == ShellTypeScale.denial.medium &&
      tokens.type.regular == ShellTypeScale.denial.regular;

  /// The glyph of a row or a button whose thing is on, a joined network or a
  /// connected device: [own] is the ink of Denial's accent fill.
  Color onGlyph(Color own) => _fills ? own : accentInk;

  /// A round button on a panel that is on, such as the one of a radio: its
  /// fill and its glyph, told from those it has while it is off.
  ShellMark get switchedOn => markOn(
    accentPalette.container,
    ground: painted(colors.panelBackground),
    ink: onGlyph(accentPalette.onContainer),
    off: colors.surfaceContainerHigh,
    rest: colors.textSecondary,
  );

  /// The fill of a round button that is all disc: [own], or the lower tier
  /// where glyphs have no plates.
  Color disc(Color own) => bareGlyphs ? surface(ShellSurfaceTier.tier1) : own;

  /// Whether the theme's surfaces show nothing through them.
  bool get opaque => tokens.surfaces == ShellSurfaces.opaque;

  /// The fill of a floating [surface] that does not follow the user's
  /// opacity: at [alpha], or its own; whole in an opaque theme.
  Color veiled(Color surface, [double? alpha]) =>
      surface.withValues(alpha: opaque ? 1 : alpha);

  /// Whether a glyph beside words stands without a plate.
  bool get bareGlyphs => tokens.components.glyphs == ShellGlyphShape.bare;
}

extension ShellRolesBuildContext on BuildContext {
  FontWeight nameWeight(FontWeight own) => shellTheme.nameWeight(own);
  FontWeight textWeight(FontWeight own) => shellTheme.textWeight(own);

  /// The named text roles as the theme has them, without a colour. In a
  /// widget, never the constants of `ShellText`: they are Denial's.
  ShellTextRoles get textRoles => shellTheme.tokens.type.roles;
}

/// The glyph that leads a row or a header. Denial sets it on a plate of
/// [fill] in [ink]; a theme with bare glyphs draws the glyph alone, in the
/// second ink, or in the accent for a thing that is [on]. It takes the same
/// room either way.
///
/// A disc that is a button of its own is not a plate: see
/// [ShellThemeRoles.disc].
class ShellGlyphPlate extends StatelessWidget {
  const ShellGlyphPlate({
    super.key,
    required this.size,
    required this.glyph,
    required this.icon,
    required this.fill,
    required this.ink,
    this.borderRadius,
    this.border,
    this.on = false,
    this.enabled = true,
  });

  final double size;
  final double glyph;
  final IconData icon;
  final Color fill;
  final Color ink;

  /// The plate's corners; null is a disc.
  final BorderRadius? borderRadius;
  final BoxBorder? border;

  /// Whether what the glyph stands for is on.
  final bool on;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    if (theme.bareGlyphs) {
      return SizedBox.square(
        dimension: size,
        child: ShellIcon(
          icon,
          size: glyph,
          color: !enabled
              ? theme.colors.textTertiary
              : on
              ? theme.accentInk
              : theme.colors.textSecondary,
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: borderRadius,
        shape: borderRadius == null ? BoxShape.circle : BoxShape.rectangle,
        border: border,
      ),
      child: SizedBox.square(
        dimension: size,
        child: ShellIcon(
          icon,
          size: glyph,
          color: theme.inkOn(ink, [theme.colors.panelBackground, fill]),
        ),
      ),
    );
  }
}
