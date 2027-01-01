import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show LongPressGestureRecognizer;
import 'package:material_ui/material_ui.dart'
    show CircularProgressIndicator, Icons, IconData;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/dashboard.dart' show QuickTileTint;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/effects.dart';

import '../../state/mobile_quick_tile_layout.dart';
import '../liquid/liquid.dart';
import '../liquid/water_reveal.dart';
import 'quick_tile_subtitle.dart';
import 'shade_reference_geometry.dart';

part 'quick_settings_grid.dart';
part 'quick_tile_meter.dart';
part 'quick_tile_pour.dart';
part 'shade_buttons.dart';

/// A single quick-settings tile. Animates its surface between the off and
/// active (accent) states.
class QuickTile extends StatefulWidget {
  const QuickTile({
    super.key,
    required this.icon,
    required this.title,
    required this.active,
    required this.onTap,
    this.onLongPress,
    this.subtitle,
    this.wide = false,
    this.enabled = true,
    this.busy = false,
    this.tint = QuickTileTint.none,
    this.onDetails,
    this.detailsExpanded,
    this.isAction = false,
    this.semanticLabel,
    this.shortSubtitle,
    this.meter,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool wide;
  final bool enabled;
  final bool busy;

  /// The glyph's colour for something that waits for the user, on or off.
  final QuickTileTint tint;
  final VoidCallback? onDetails;
  final bool? detailsExpanded;
  final bool isAction;
  final String? semanticLabel;

  /// What a wide tile says instead where [subtitle] would be cut off.
  final String? shortSubtitle;

  /// A wide tile's bar under its line: how much of something is used.
  final QuickTileMeter? meter;

  /// How tall a wide tile must be for its words, in the reader's text size,
  /// and for the button at its end: [least] where that is enough, as it is
  /// in Denial without a theme.
  static double wideHeight(
    BuildContext context, {
    required double least,
    required bool subtitle,
    required bool details,
  }) {
    final theme = context.shellTheme;
    if (theme.isPlain) return least;
    final shade = theme.tokens.shade;
    double line(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'Ág',
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final words =
        line(shade.title) +
        (subtitle ? shade.lineGap + line(shade.subtitle) : 0);
    return math.max(
      least,
      shade.wideTilePadding.vertical +
          math.max(words, details ? shade.detailsExpandSize : 0),
    );
  }

  @override
  State<QuickTile> createState() => _QuickTileState();
}

class _QuickTileState extends State<QuickTile>
    with SingleTickerProviderStateMixin {
  bool _focused = false;
  late final _TilePour _pour = _TilePour(this, widget.active);

  /// Only for a theme whose pressed controls step up a tier.
  final ShellPressState _press = ShellPressState();

  @override
  void initState() {
    super.initState();
    _press.addListener(_pressChanged);
  }

  void _pressChanged() => setState(() {});

  /// Where the last tap landed across the tile, 0 to 1; the liquid pours
  /// in or drains out there. A state that changes much later, or from
  /// elsewhere, pours from the middle.
  double _tapAt = 0.5;
  DateTime _tappedAt = DateTime(0);

  ValueListenable<double>? _reveal;
  double _revealAmount = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pour.reduced = liquidMotionReducedOf(context);
    final reveal = LiquidRevealScope.maybeOf(context);
    if (reveal != _reveal) {
      _reveal?.removeListener(_revealChanged);
      _reveal = reveal?..addListener(_revealChanged);
      _revealAmount = reveal?.value ?? 1;
    }
  }

  /// While the shade carries the tile, a lit tile's liquid rides below the
  /// brim and sloshes with the motion; at rest it is simply full.
  void _revealChanged() {
    final amount = _reveal!.value;
    _pour.stir(amount, amount - _revealAmount, fromEmpty: _revealAmount <= 0);
    _revealAmount = amount;
  }

  @override
  void didUpdateWidget(covariant QuickTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    final recent =
        DateTime.now().difference(_tappedAt) < const Duration(seconds: 3);
    _pour.turn(widget.active, at: recent ? _tapAt : 0.5);
    _tappedAt = DateTime(0);
  }

  @override
  void dispose() {
    _reveal?.removeListener(_revealChanged);
    _pour.dispose();
    _press.dispose();
    super.dispose();
  }

  void _noteTap(TapUpDetails details) {
    final width = context.size?.width ?? 0;
    if (width <= 0) return;
    _tapAt = (details.localPosition.dx / width).clamp(0.05, 0.95).toDouble();
    _tappedAt = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final states = theme.tokens.states;
    _press.minimum = theme.tokens.motion.pressHold;
    final under = [
      theme.panelColor(theme.colors.panelBackground),
      _offFill(context),
    ];
    var off = _TileInk(
      foreground: theme.inkOn(theme.colors.panelText, under),
      secondary: theme.inkOn(theme.colors.textTertiary, under),
    );
    // Without accent fills a tile that is on keeps the ink of one that is
    // off; only its glyph takes the accent.
    var on = states.accentFills
        ? _TileInk(
            foreground: context.shellTheme.onAction,
            secondary: theme.fadedInk(theme.onAction, 0.78, [theme.action]),
          )
        : _TileInk(
            foreground: theme.colors.panelText,
            secondary: theme.colors.textTertiary,
            glyph: theme.accentInk,
          );
    final pressable = states.pressTier && widget.enabled;
    final ground = under.first.withValues(alpha: 1);
    final own = states.accentFills
        ? theme.action
        : theme.surface(ShellSurfaceTier.tier2);
    // Where someone allows or connects, a tile that is on is never like one
    // that is off, whatever its words say.
    final mark = theme.isChecked
        ? theme.markOn(
            own,
            ground: ground,
            // At rest: a finger on it must not change what is on.
            off: _offFill(context, pressed: false),
            ink: on.glyph,
            rest: off.glyph,
          )
        : (fill: own, ink: on.glyph);
    _onFill = mark.fill == own ? own : Color.alphaBlend(mark.fill, ground);
    if (_onFill != own) {
      on = _TileInk(
        foreground: theme.inkOn(mark.ink, [_onFill]),
        secondary: theme.inkOn(mark.ink, [_onFill]),
      );
    }
    off = off.tinted(_tintOn(theme, under));
    on = on.tinted(_tintOn(theme, [ground, _onFill]));
    final radius = theme.scaledRadius(theme.tokens.shade.tileRadius);

    return Semantics(
      button: true,
      explicitChildNodes: widget.onDetails != null,
      enabled: widget.enabled || widget.onLongPress != null,
      toggled: widget.isAction ? null : widget.active,
      label:
          widget.semanticLabel ??
          (widget.subtitle == null
              ? widget.title
              : context.l10n.commonTitleAndSubtitle(
                  widget.title,
                  widget.subtitle!,
                )),
      child: FocusableActionDetector(
        enabled: widget.enabled,
        mouseCursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.enabled) {
                widget.onTap();
              }
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: pressable ? (_) => _press.down() : null,
          onTapCancel: pressable ? _press.up : null,
          onTapUp: widget.enabled
              ? (details) {
                  if (pressable) _press.up();
                  _noteTap(details);
                }
              : null,
          onTap: widget.enabled ? widget.onTap : null,
          // A locked SIM or a busy radio can still open its Settings page.
          onLongPress: widget.onLongPress,
          onSecondaryTap: widget.onLongPress,
          // A tile repaints every frame its liquid moves. On its own layer
          // the other tiles keep their recorded pictures, and the engine
          // reuses what it rendered for them.
          child: RepaintBoundary(
            child: widget.wide
                ? _buildWide(off, on, radius)
                : _buildSmall(off, on, radius),
          ),
        ),
      ),
    );
  }

  /// The glyph's own colour over [fills]; null leaves it the tile's ink, as
  /// where the colour cannot be told from what is under it: the accent on a
  /// tile that is on and filled with it.
  Color? _tintOn(ShellThemeData theme, List<Color> fills) {
    final own = switch (widget.tint) {
      QuickTileTint.none => null,
      // An accent fill has an ink of its own, and no other is read on it.
      QuickTileTint.plain =>
        theme.tokens.states.accentFills ? null : theme.colors.panelText,
      QuickTileTint.accent => theme.accentInk,
      QuickTileTint.warning => theme.colors.performanceWarning,
    };
    return own != null && shellInkOn(own, fills) == own ? own : null;
  }

  /// The fill of the tile while it is on.
  Color _onFill = const Color(0x00000000);

  /// The fill of the tile while it is off.
  Color _offFill(BuildContext context, {bool? pressed}) {
    final theme = context.shellTheme;
    return pressed ?? _press.value
        ? theme.surface(ShellSurfaceTier.tier2)
        : QuickTileDialogGrid.maybeOf(context) != null
        ? theme.colors.panelText.withValues(
            alpha: theme.tokens.shade.dialogTileFill,
          )
        : theme.tokens.states.opaqueTiers
        ? theme.surface(ShellSurfaceTier.tier1)
        : theme.cardColor(theme.colors.tileOff);
  }

  /// The line under the name, unless the theme leaves out a word that
  /// only repeats whether the tile is on.
  String? _shownSubtitle(BuildContext context) {
    final subtitle = widget.subtitle;
    if (subtitle == null || context.shellTokens.states.stateEchoes) {
      return subtitle;
    }
    final l10n = context.l10n;
    return subtitle == l10n.commonOn || subtitle == l10n.commonOff
        ? null
        : subtitle;
  }

  Widget _buildWide(_TileInk off, _TileInk on, double radius) {
    final visualScale = ShadeReferenceGeometry.tileIconScaleOf(context);
    final shade = context.shellTokens.shade;
    return _animatedSurface(
      radius: radius,
      content: (ink) => Padding(
        padding: shade.wideTilePadding,
        child: Row(
          children: [
            SizedBox.square(
              dimension: shade.wideGlyphBox,
              child: Center(
                child: widget.busy
                    ? SizedBox.square(
                        dimension: shade.wideSpinner * visualScale,
                        child: CircularProgressIndicator(
                          strokeWidth: shade.spinnerStroke * visualScale,
                          color: ink.foreground,
                        ),
                      )
                    : ShellIcon(
                        widget.icon,
                        color: ink.glyph,
                        size: shade.wideGlyph * visualScale,
                      ),
              ),
            ),
            SizedBox(width: shade.glyphGap),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: shade.title.copyWith(color: ink.foreground),
                  ),
                  if (_shownSubtitle(context) case final subtitle?) ...[
                    SizedBox(height: shade.lineGap),
                    QuickTileSubtitle(
                      subtitle,
                      short: widget.shortSubtitle,
                      style: shade.subtitle.copyWith(color: ink.secondary),
                    ),
                  ],
                  if (widget.meter case final meter?) ...[
                    SizedBox(height: shade.meterGap),
                    QuickTileMeterBar(meter: meter, ink: ink.secondary),
                  ],
                ],
              ),
            ),
            if (widget.onDetails != null)
              _TileDetailsButton(
                label: context.l10n.quickSettingsOpenDetails(widget.title),
                foreground: ink.foreground,
                expanded: widget.detailsExpanded,
                onPressed: widget.onDetails!,
              ),
          ],
        ),
      ),
      off: off,
      on: on,
    );
  }

  Widget _buildSmall(_TileInk off, _TileInk on, double radius) {
    final visualScale = ShadeReferenceGeometry.tileIconScaleOf(context);
    final shade = context.shellTokens.shade;
    return _animatedSurface(
      radius: radius,
      off: off,
      on: on,
      content: (ink) => Center(
        child: widget.busy
            ? SizedBox.square(
                dimension: shade.smallSpinner * visualScale,
                child: CircularProgressIndicator(
                  strokeWidth: shade.spinnerStroke * visualScale,
                  color: ink.foreground,
                ),
              )
            : ShellIcon(
                widget.icon,
                color: ink.glyph,
                size: shade.smallGlyph * visualScale,
              ),
      ),
    );
  }

  /// The tile's surface: off glass, with the accent poured in as liquid
  /// when it turns on and drained out when it turns off. The contents are
  /// drawn in the off ink above the liquid and in the on ink beneath it.
  Widget _animatedSurface({
    required double radius,
    required _TileInk off,
    required _TileInk on,
    required Widget Function(_TileInk ink) content,
  }) {
    final theme = ShellTheme.of(context);
    final glass = theme.transparencyMode == ShellTransparencyMode.glass;
    final inDialog = QuickTileDialogGrid.maybeOf(context) != null;
    final states = theme.tokens.states;
    final outlined = !glass && states.inFlowOutlines;
    // A theme that keeps the accent for what is on rings focus in ink.
    final focus = states.accentFills
        ? context.shellTheme.focusLine
        : context.shellColors.textSecondary;
    final colors = _TileSurfaceColors(
      off: _offFill(context),
      on: _onFill,
      offBorder: _focused
          ? focus
          : outlined
          ? context.shellColors.hairlineSoft
          : null,
      onBorder: _focused
          ? focus
          : outlined && states.accentFills
          ? context.shellTheme.actionLine
          : null,
      borderWidth: _focused
          ? theme.tokens.shade.focusBorder
          : theme.tokens.shade.border,
    );
    // The liquid moves in the clippers and the painter; the tree is rebuilt
    // only when the tile turns full, empty or in between.
    return ValueListenableBuilder<_PourPhase>(
      valueListenable: _pour.phase,
      builder: (context, phase, _) {
        final dry = phase.dry;
        final wet = phase.wet;
        Widget layer(_TileInk ink, bool liquid, bool shown) => Visibility(
          visible: shown,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          // Only the layer of the state the tile is turning to takes input;
          // a hidden layer's spinner does not tick.
          child: TickerMode(
            enabled: shown,
            child: IgnorePointer(
              ignoring: liquid != widget.active,
              child: ExcludeSemantics(
                excluding: liquid != widget.active,
                child: ClipPath(
                  clipper: _PourClipper(_pour, liquid: liquid),
                  clipBehavior: dry && wet ? Clip.antiAlias : Clip.none,
                  child: content(ink),
                ),
              ),
            ),
          ),
        );
        // Only an off tile frosts its backdrop, as before the liquid: a lit
        // tile sloshing below its brim does not pay for a blur.
        return ShellBackdropBlur(
          grouped: BackdropGroup.of(context) != null,
          blur:
              !inDialog &&
              !widget.active &&
              glass &&
              theme.effectivePanelOpacity < 1,
          borderRadius: BorderRadius.circular(radius),
          // The painter rounds the tile itself.
          clipUnfiltered: false,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _TileSurfacePainter(_pour, colors, radius),
              child: Stack(
                fit: StackFit.expand,
                children: [layer(off, false, dry), layer(on, true, wet)],
              ),
            ),
          ),
        );
      },
    );
  }
}

@immutable
class _TileInk {
  const _TileInk({
    required this.foreground,
    required this.secondary,
    Color? glyph,
  }) : glyph = glyph ?? foreground;

  final Color foreground;
  final Color secondary;

  /// The tile's glyph; its foreground unless the theme marks it.
  final Color glyph;

  _TileInk tinted(Color? tint) => tint == null
      ? this
      : _TileInk(foreground: foreground, secondary: secondary, glyph: tint);
}

@immutable
class _TileSurfaceColors {
  const _TileSurfaceColors({
    required this.off,
    required this.on,
    required this.offBorder,
    required this.onBorder,
    required this.borderWidth,
  });

  final Color off;
  final Color on;
  final Color? offBorder;
  final Color? onBorder;
  final double borderWidth;

  @override
  bool operator ==(Object other) =>
      other is _TileSurfaceColors &&
      other.off == off &&
      other.on == on &&
      other.offBorder == offBorder &&
      other.onBorder == onBorder &&
      other.borderWidth == borderWidth;

  @override
  int get hashCode => Object.hash(off, on, offBorder, onBorder, borderWidth);
}

IconData quickSettingsProfileIcon(String profile) => switch (profile) {
  PowerProfile.powerSave => Icons.energy_savings_leaf_rounded,
  PowerProfile.performance => Icons.speed_rounded,
  _ => Icons.balance_rounded,
};

String quickSettingsProfileLabel(String profile, AppLocalizations l10n) =>
    switch (profile) {
      PowerProfile.powerSave => l10n.quickSettingsBatterySaver,
      PowerProfile.performance => l10n.quickSettingsHighPerformance,
      _ => l10n.quickSettingsBalanced,
    };
