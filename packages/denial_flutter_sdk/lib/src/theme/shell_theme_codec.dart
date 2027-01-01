import 'package:flutter/widgets.dart';

import 'shell_accent_rule.dart';
import 'shell_closing_tokens.dart';
import 'shell_color_scheme.dart';
import 'shell_color_tokens.dart';
import 'shell_component_tokens.dart';
import 'shell_curve_scale.dart';
import 'shell_density.dart';
import 'shell_design_tokens.dart';
import 'shell_elevation_tokens.dart';
import 'shell_home_tokens.dart';
import 'shell_lock_tokens.dart';
import 'shell_motion_scale.dart';
import 'shell_notification_tokens.dart';
import 'shell_radius_scale.dart';
import 'shell_recents_tokens.dart';
import 'shell_shade_tokens.dart';
import 'shell_space_scale.dart';
import 'shell_state_style.dart';
import 'shell_theme_fields.dart';
import 'shell_top_bar_tokens.dart';
import 'shell_type_scale.dart';

part 'shell_theme_codec_colors.dart';
part 'shell_theme_codec_home.dart';
part 'shell_theme_codec_lock.dart';
part 'shell_theme_codec_values.dart';

/// [d] with the fields [f] has: a theme file's `shell` section.
///
/// Every function here lists one token class's fields, by their own names.
/// A field added to a token class is added here too; the test
/// shell_theme_codec_test.dart fails until it is.
///
/// [surfaces] is not the section's: the theme file has one for the shell and
/// the apps.
ShellDesignTokens shellDesignTokens(
  ShellThemeFields f,
  ShellDesignTokens d, {
  required String id,
  required ShellSurfaces? surfaces,
}) {
  ShellTopBarTokens? barBefore;
  final components = f.object('components', d.components, (fields, current) {
    barBefore = _barFromShape(fields);
    return _componentTokens(fields, current);
  });
  return ShellDesignTokens(
    id: id,
    fontFamily: f.field('fontFamily', d.fontFamily, As.family),
    colors: f.object('colors', d.colors, _colorTokens),
    type: f.object('type', d.type, _typeScale),
    space: f.object('space', d.space, _spaceScale),
    radii: f.object('radii', d.radii, _radiusScale),
    surfaces: surfaces,
    states: f.object('states', d.states, _stateStyle),
    elevation: f.object('elevation', d.elevation, _elevationTokens),
    motion: f.object('motion', d.motion, _motionScale),
    shade: f.object('shade', d.shade, _shadeTokens),
    accent: f.object('accent', d.accent, _accentRule),
    closing: f.object('closing', d.closing, _closingTokens),
    home: f.object('home', d.home, _homeTokens),
    lock: f.object('lock', d.lock, _lockTokens),
    notifications: f.object(
      'notifications',
      d.notifications,
      _notificationTokens,
    ),
    recents: f.object('recents', d.recents, _recentsTokens),
    components: components,
    topBar: f.object('topBar', barBefore ?? d.topBar, _topBarTokens),
  );
}

ShellTypeScale _typeScale(ShellThemeFields f, ShellTypeScale d) =>
    ShellTypeScale(
      touch: f.object('touch', d.touch, _typeSteps),
      pointer: f.object('pointer', d.pointer, _typeSteps),
      regular: f.field('regular', d.regular, As.weight),
      medium: f.field('medium', d.medium, As.weight),
      roles: f.object('roles', d.roles, _textRoles),
    );

ShellTypeSteps _typeSteps(ShellThemeFields f, ShellTypeSteps d) =>
    ShellTypeSteps(
      display: f.object('display', d.display, _typeStep),
      heading: f.object('heading', d.heading, _typeStep),
      title: f.object('title', d.title, _typeStep),
      body: f.object('body', d.body, _typeStep),
      caption: f.object('caption', d.caption, _typeStep),
    );

ShellTypeStep _typeStep(ShellThemeFields f, ShellTypeStep d) => ShellTypeStep(
  f.field('size', d.size, As.textSize),
  f.field('weight', d.weight, As.weight),
  height: f.field('height', d.height, const Optional(As.ratio)),
);

ShellTextRoles _textRoles(ShellThemeFields f, ShellTextRoles d) =>
    ShellTextRoles(
      base: f.object('base', d.base, _textStyle),
      statusClock: f.object('statusClock', d.statusClock, _textStyle),
      systemBarValue: f.object('systemBarValue', d.systemBarValue, _textStyle),
      systemBarCaption: f.object(
        'systemBarCaption',
        d.systemBarCaption,
        _textStyle,
      ),
      shadeClock: f.object('shadeClock', d.shadeClock, _textStyle),
      shadeDate: f.object('shadeDate', d.shadeDate, _textStyle),
      lockClock: f.object('lockClock', d.lockClock, _textStyle),
      lockDate: f.object('lockDate', d.lockDate, _textStyle),
      lockStatus: f.object('lockStatus', d.lockStatus, _textStyle),
      lockChip: f.object('lockChip', d.lockChip, _textStyle),
      cardTitle: f.object('cardTitle', d.cardTitle, _textStyle),
    );

ShellSpaceScale _spaceScale(ShellThemeFields f, ShellSpaceScale d) =>
    ShellSpaceScale(
      touchUnit: f.field('touchUnit', d.touchUnit, As.length),
      pointerUnit: f.field('pointerUnit', d.pointerUnit, As.length),
    );

ShellMotionScale _motionScale(ShellThemeFields f, ShellMotionScale d) {
  // As the theme gave them: the user's animation speed applies on top.
  final tuned = d.tuned;
  return ShellMotionScale(
    pressHold: f.field('pressHold', tuned.pressHold, As.duration),
    microIn: f.field('microIn', tuned.microIn, As.duration),
    microOut: f.field('microOut', tuned.microOut, As.duration),
    quick: f.field('quick', tuned.quick, As.duration),
    settle: f.field('settle', tuned.settle, As.duration),
    structural: f.field('structural', tuned.structural, As.duration),
    curves: f.object('curves', d.curves, _curveScale),
    spring: f.object('spring', d.spring, _spring),
    liquid: f.field('liquid', d.liquid, As.flag),
  );
}

ShellAccentRule _accentRule(ShellThemeFields f, ShellAccentRule d) =>
    ShellAccentRule(contrast: f.field('contrast', d.contrast, As.contrast));

ShellRadiusScale _radiusScale(ShellThemeFields f, ShellRadiusScale d) =>
    ShellRadiusScale(
      base: f.field('base', d.base, As.length),
      panel: f.field('panel', d.panel, As.length),
      notification: f.field('notification', d.notification, As.length),
      tile: f.field('tile', d.tile, As.length),
      tileWide: f.field('tileWide', d.tileWide, As.length),
      chip: f.field('chip', d.chip, As.length),
      roundButton: f.field('roundButton', d.roundButton, As.length),
      pointerShare: f.field('pointerShare', d.pointerShare, As.ratio),
      nestedShare: f.field('nestedShare', d.nestedShare, As.ratio),
    );

ShellStateStyle _stateStyle(ShellThemeFields f, ShellStateStyle d) =>
    ShellStateStyle(
      opaqueTiers: f.field('opaqueTiers', d.opaqueTiers, As.flag),
      inFlowOutlines: f.field('inFlowOutlines', d.inFlowOutlines, As.flag),
      highlightShare: f.field('highlightShare', d.highlightShare, As.share),
      highlightInset: f.field(
        'highlightInset',
        d.highlightInset,
        const Optional(ByInput(As.length)),
      ),
      accentFills: f.field('accentFills', d.accentFills, As.flag),
      pressTier: f.field('pressTier', d.pressTier, As.flag),
      stateEchoes: f.field('stateEchoes', d.stateEchoes, As.flag),
      veil: f.field('veil', d.veil, As.share),
      hover: f.field('hover', d.hover, As.share),
      scrim: f.field('scrim', d.scrim, As.share),
    );

ShellShadeTokens _shadeTokens(ShellThemeFields f, ShellShadeTokens d) =>
    ShellShadeTokens(
      tileRadius: f.field('tileRadius', d.tileRadius, As.length),
      wideTilePadding: f.object('wideTilePadding', d.wideTilePadding, _insets),
      wideGlyphBox: f.field('wideGlyphBox', d.wideGlyphBox, As.length),
      wideGlyph: f.field('wideGlyph', d.wideGlyph, As.length),
      wideSpinner: f.field('wideSpinner', d.wideSpinner, As.length),
      glyphGap: f.field('glyphGap', d.glyphGap, As.length),
      lineGap: f.field('lineGap', d.lineGap, As.length),
      meterGap: f.field('meterGap', d.meterGap, As.length),
      meterHeight: f.field('meterHeight', d.meterHeight, As.length),
      meterTrack: f.field('meterTrack', d.meterTrack, As.share),
      smallGlyph: f.field('smallGlyph', d.smallGlyph, As.length),
      smallSpinner: f.field('smallSpinner', d.smallSpinner, As.length),
      spinnerStroke: f.field('spinnerStroke', d.spinnerStroke, As.length),
      title: f.object('title', d.title, _textStyle),
      subtitle: f.object('subtitle', d.subtitle, _textStyle),
      dialogTileFill: f.field('dialogTileFill', d.dialogTileFill, As.share),
      detailsRadius: f.field('detailsRadius', d.detailsRadius, As.length),
      detailsSize: f.field('detailsSize', d.detailsSize, As.length),
      detailsExpandSize: f.field(
        'detailsExpandSize',
        d.detailsExpandSize,
        As.length,
      ),
      detailsGlyph: f.field('detailsGlyph', d.detailsGlyph, As.length),
      roundButtonRadius: f.field(
        'roundButtonRadius',
        d.roundButtonRadius,
        As.length,
      ),
      roundButtonSize: f.field('roundButtonSize', d.roundButtonSize, As.length),
      roundButtonGlyph: f.field(
        'roundButtonGlyph',
        d.roundButtonGlyph,
        As.length,
      ),
      actionGap: f.field('actionGap', d.actionGap, As.length),
      border: f.field('border', d.border, As.length),
      focusBorder: f.field('focusBorder', d.focusBorder, As.length),
    );

ShellClosingTokens _closingTokens(ShellThemeFields f, ShellClosingTokens d) =>
    ShellClosingTokens(
      words: f.field('words', d.words, As.flag),
      fontSize: f.field('fontSize', d.fontSize, As.textSize),
      weight: f.field('weight', d.weight, As.weight),
      secondaryInk: f.field('secondaryInk', d.secondaryInk, As.flag),
      minExtent: f.field('minExtent', d.minExtent, As.length),
      headGap: f.field('headGap', d.headGap, As.length),
    );

ShellRecentsTokens _recentsTokens(ShellThemeFields f, ShellRecentsTokens d) =>
    ShellRecentsTokens(
      load: f.field('load', d.load, const Choice(ShellRecentsLoad.values)),
      cardLabel: f.optionalObject('cardLabel', d.cardLabel, _textStyle),
      cardFitsRoom: f.field('cardFitsRoom', d.cardFitsRoom, As.flag),
      sampleBlend: f.field('sampleBlend', d.sampleBlend, As.duration),
      chevron: f.field('chevron', d.chevron, As.length),
      bad: f.field('bad', d.bad, As.color),
    );

/// The bar's shapes by the names `components.topBar` had for them, before
/// `topBar.style` said it.
enum _TopBarShape { cards, strip }

ShellTopBarTokens? _barFromShape(ShellThemeFields f) =>
    switch (f.retired('topBar', const Choice(_TopBarShape.values))) {
      null => null,
      _TopBarShape.cards => ShellTopBarTokens.denial,
      _TopBarShape.strip => ShellTopBarTokens.line,
    };

ShellTopBarTokens _topBarTokens(ShellThemeFields f, ShellTopBarTokens d) =>
    ShellTopBarTokens(
      style: f.field('style', d.style, const Choice(ShellTopBarStyle.values)),
      item: f.field('item', d.item, As.barItem),
      itemInset: f.field('itemInset', d.itemInset, As.barGap),
      itemGap: f.field('itemGap', d.itemGap, As.barGap),
      edgeInset: f.field('edgeInset', d.edgeInset, As.barGap),
      groupGap: f.field('groupGap', d.groupGap, As.barGap),
      glyph: f.field('glyph', d.glyph, As.barItem),
      trayIcon: f.field('trayIcon', d.trayIcon, As.barItem),
      songWidth: f.field('songWidth', d.songWidth, As.length),
      menuWidth: f.field('menuWidth', d.menuWidth, As.barMenu),
      menuRow: f.field('menuRow', d.menuRow, As.barItem),
      menuInset: f.field('menuInset', d.menuInset, As.barGap),
      menuGap: f.field('menuGap', d.menuGap, As.barGap),
      dashboardAtTime: f.field('dashboardAtTime', d.dashboardAtTime, As.flag),
    );
