import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'shell_density.dart';
import 'shell_design_tokens.dart';
import 'shell_home_tokens.dart';
import 'shell_lock_tokens.dart';
import 'shell_shade_tokens.dart';
import 'shell_space_scale.dart';
import 'shell_state_style.dart';
import 'shell_type_scale.dart';

/// The least a row or a button measures that a finger acts on.
const double shellTouchFloor = 48;

final _checked = Expando<ShellDesignTokens>('ShellDesignTokens checked');

/// [tokens] with each size that a control or its answer depends on between a
/// floor and a limit: a file may say 0, and 10000. A dot that is not there
/// hides how much of a PIN is typed, and a row of no height what it does.
///
/// No floor is over Denial's own value, and no limit under it; what a finger
/// hits has Denial's own, or [shellTouchFloor], for its floor. What has no
/// say in whether something can be seen or hit stays the theme's: corners,
/// shadows, times. What a layout already shares out by the room there is, a
/// limit here only keeps from taking all of it.
ShellDesignTokens checkedTokens(ShellDesignTokens tokens) =>
    _checked[tokens] ??= tokens.sized(
      type: _type(tokens.type),
      space: ShellSpaceScale(
        touchUnit: _within(tokens.space.touchUnit, 0, 44),
        pointerUnit: _within(tokens.space.pointerUnit, 0, 24),
      ),
      states: _states(tokens.states),
      shade: _shade(tokens.shade),
      home: _home(tokens.home),
      lock: _lock(tokens.lock),
    );

double _within(double own, num least, num most) =>
    own.clamp(least, most).toDouble();

/// [own] at a size that can be read and fits a line of a button, its lines
/// and letters neither over each other nor apart.
TextStyle _text(
  TextStyle own,
  double least,
  double most, {
  double line = 0.95,
}) => own.copyWith(
  fontSize: own.fontSize?.clamp(least, most).toDouble(),
  height: own.height?.clamp(line, 1.8).toDouble(),
  letterSpacing: own.letterSpacing?.clamp(-1, 2).toDouble(),
);

EdgeInsets _insets(EdgeInsets own, EdgeInsets least, double most) =>
    EdgeInsets.fromLTRB(
      _within(own.left, least.left, most),
      _within(own.top, least.top, most),
      _within(own.right, least.right, most),
      _within(own.bottom, least.bottom, most),
    );

ShellTypeScale _type(ShellTypeScale own) {
  // Three quarters of Denial's to one and a half of it.
  ShellTypeStep step(ShellTypeStep own, ShellTypeStep denial) => ShellTypeStep(
    _within(own.size, math.max(10, denial.size * 0.75), denial.size * 1.5),
    own.weight,
    height: own.height?.clamp(0.95, 1.8).toDouble(),
  );
  ShellTypeSteps steps(ShellTypeSteps own, ShellTypeSteps denial) =>
      ShellTypeSteps(
        display: step(own.display, denial.display),
        heading: step(own.heading, denial.heading),
        title: step(own.title, denial.title),
        body: step(own.body, denial.body),
        caption: step(own.caption, denial.caption),
      );
  TextStyle role(TextStyle own, TextStyle denial) => _text(
    own,
    math.max(10, denial.fontSize! * 0.75),
    denial.fontSize! * 1.5,
    // Where Denial leaves the line to the face, about what one takes.
    line: denial.height ?? 1.2,
  );
  const denial = ShellTypeScale.denial;
  final roles = own.roles;
  return ShellTypeScale(
    touch: steps(own.touch, denial.touch),
    pointer: steps(own.pointer, denial.pointer),
    regular: own.regular,
    medium: own.medium,
    roles: ShellTextRoles(
      base: role(roles.base, denial.roles.base),
      statusClock: role(roles.statusClock, denial.roles.statusClock),
      systemBarValue: role(roles.systemBarValue, denial.roles.systemBarValue),
      systemBarCaption: role(
        roles.systemBarCaption,
        denial.roles.systemBarCaption,
      ),
      shadeClock: role(roles.shadeClock, denial.roles.shadeClock),
      shadeDate: role(roles.shadeDate, denial.roles.shadeDate),
      lockClock: role(roles.lockClock, denial.roles.lockClock),
      lockDate: role(roles.lockDate, denial.roles.lockDate),
      lockStatus: role(roles.lockStatus, denial.roles.lockStatus),
      lockChip: role(roles.lockChip, denial.roles.lockChip),
      cardTitle: role(roles.cardTitle, denial.roles.cardTitle),
    ),
  );
}

/// A highlight that stands in too far from its row leaves its words, which
/// are inked for it, beside it.
ShellStateStyle _states(ShellStateStyle own) => ShellStateStyle(
  opaqueTiers: own.opaqueTiers,
  inFlowOutlines: own.inFlowOutlines,
  highlightShare: _within(own.highlightShare, 0, 0.3),
  highlightInset: switch (own.highlightInset) {
    null => null,
    final inset => ShellByInput(
      touch: _within(inset.touch, 0, 10),
      pointer: _within(inset.pointer, 0, 6),
    ),
  },
  accentFills: own.accentFills,
  pressTier: own.pressTier,
  stateEchoes: own.stateEchoes,
  veil: own.veil,
  hover: own.hover,
  scrim: own.scrim,
);

ShellHomeTokens _home(ShellHomeTokens own) => ShellHomeTokens(
  label: own.label,
  labelShadowBlur: own.labelShadowBlur,
  drawer: own.drawer,
  folder: own.folder,
  holdMenu: _holdMenu(own.holdMenu),
  editor: own.editor,
);

ShellHoldMenuTokens _holdMenu(ShellHoldMenuTokens own) => ShellHoldMenuTokens(
  width: _within(own.width, 200, 400),
  row: _within(own.row, shellTouchFloor, 72),
  divider: _within(own.divider, 1, 32),
  padding: _within(own.padding, 0, 16),
  iconGap: _within(own.iconGap, 0, 32),
  margin: _within(own.margin, 0, 24),
  radius: own.radius,
  dim: own.dim,
  open: own.open,
  handOff: own.handOff,
  fold: own.fold,
  shadow: own.shadow,
  rowInset: _within(own.rowInset, 4, 24),
  rowIcon: _within(own.rowIcon, 16, 40),
  glyph: math.min(_within(own.glyph, 14, 36), _within(own.rowIcon, 16, 40)),
  rowRadius: own.rowRadius,
  press: own.press,
  pressDuration: own.pressDuration,
  rowText: _text(own.rowText, 12, 24),
);

ShellShadeTokens _shade(ShellShadeTokens own) => ShellShadeTokens(
  tileRadius: own.tileRadius,
  wideTilePadding: _insets(own.wideTilePadding, EdgeInsets.zero, 16),
  wideGlyphBox: _within(own.wideGlyphBox, 24, 56),
  wideGlyph: _within(own.wideGlyph, 14, 40),
  wideSpinner: _within(own.wideSpinner, 12, 40),
  glyphGap: _within(own.glyphGap, 0, 16),
  lineGap: _within(own.lineGap, 0, 12),
  smallGlyph: _within(own.smallGlyph, 16, 44),
  smallSpinner: _within(own.smallSpinner, 12, 40),
  spinnerStroke: _within(own.spinnerStroke, 1, 6),
  title: _text(own.title, 12, 26),
  subtitle: _text(own.subtitle, 10, 20),
  dialogTileFill: own.dialogTileFill,
  detailsRadius: own.detailsRadius,
  detailsSize: _within(own.detailsSize, 24, 48),
  detailsExpandSize: _within(own.detailsExpandSize, 44, 64),
  detailsGlyph: _within(own.detailsGlyph, 12, 32),
  roundButtonRadius: own.roundButtonRadius,
  roundButtonSize: _within(own.roundButtonSize, 36, 64),
  roundButtonGlyph: _within(own.roundButtonGlyph, 14, 36),
  actionGap: _within(own.actionGap, 0, 32),
  border: _within(own.border, 0, 4),
  focusBorder: _within(own.focusBorder, 1, 4),
);

ShellLockTokens _lock(ShellLockTokens own) => ShellLockTokens(
  stageScrim: own.stageScrim,
  stageInsets: _insets(own.stageInsets, EdgeInsets.zero, 64),
  stageGlyph: _within(own.stageGlyph, 0, 40),
  stageGlyphGap: _within(own.stageGlyphGap, 0, 96),
  title: _text(own.title, 14, 32),
  titleGap: _within(own.titleGap, 0, 96),
  dotsGap: _within(own.dotsGap, 0, 96),
  messageHeight: _within(own.messageHeight, 16, 40),
  message: _text(own.message, 11, 20),
  padGap: _within(own.padGap, 0, 96),
  dot: _within(own.dot, 8, 24),
  // A row of twelve too wide for its place is drawn smaller, dots and all.
  dotSpacing: math.min(
    _within(own.dotSpacing, 2, 14),
    _within(own.dot, 8, 24) * 0.7,
  ),
  dotStroke: _within(own.dotStroke, 1, 3),
  columnGap: own.columnGap,
  rowGap: own.rowGap,
  digitShare: _within(own.digitShare, 0.3, 0.9),
  digitWeight: own.digitWeight,
  lettersBox: _within(own.lettersBox, 0.15, 0.3),
  lettersShare: _within(own.lettersShare, 0.12, 0.2),
  lettersWeight: own.lettersWeight,
  lettersTracking: _within(own.lettersTracking, -0.1, 0.1),
  lettersInk: own.lettersInk,
  keyRest: own.keyRest,
  keyRestDisabled: own.keyRestDisabled,
  keyPressed: own.keyPressed,
  keyPressedGlass: own.keyPressedGlass,
  keyDisabledInk: own.keyDisabledInk,
  plainKeyPressed: own.plainKeyPressed,
  keyGlyphShare: _within(own.keyGlyphShare, 0.25, 0.8),
  keyRelease: own.keyRelease,
  textKey: _text(own.textKey, 11, 20, line: 1.2),
  link: _text(own.link, 14.5, 20, line: 1.2),
  linkPadding: _insets(
    own.linkPadding,
    const EdgeInsets.fromLTRB(8, 10, 8, 10),
    24,
  ),
  hintTop: own.hintTop,
  hintMaxWidth: _within(own.hintMaxWidth, 200, 600),
  hintPadding: _insets(own.hintPadding, EdgeInsets.zero, 32),
  hintRadius: own.hintRadius,
  hintBorder: own.hintBorder,
  hintGlyph: _within(own.hintGlyph, 16, 40),
  hintGap: _within(own.hintGap, 0, 24),
  hintText: _text(own.hintText, 11, 20),
  hintFade: own.hintFade,
  glyphPlacement: own.glyphPlacement,
  glyph: own.glyph,
  centredFace: own.centredFace,
  dateFromRole: own.dateFromRole,
  faceScrim: own.faceScrim,
  statusInFaceInk: own.statusInFaceInk,
  notesBottomShare: own.notesBottomShare,
  notesOverrun: own.notesOverrun,
  notesFade: own.notesFade,
  cards: own.cards,
  notesGroups: own.notesGroups,
);
