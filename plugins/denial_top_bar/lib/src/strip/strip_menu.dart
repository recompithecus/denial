import 'package:denial_flutter_sdk/shell_icons.dart';

import 'dart:math' as math;

import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'strip_item.dart';
import 'strip_look.dart';

/// Where a menu hangs: from a part of the bar, inside the output.
@immutable
class StripMenuAnchor {
  const StripMenuAnchor({
    required this.item,
    required this.area,
    required this.side,
    required this.textDirection,
  });

  /// The part it belongs to, and the output it stays on, in the overlay.
  final Rect item;
  final Rect area;
  final PanelEdge side;
  final TextDirection textDirection;

  /// The corner the menu grows from.
  Alignment get origin {
    final after = side.isHorizontal
        ? item.center.dx > area.center.dx
        : item.center.dy > area.center.dy;
    final along = after ? 1.0 : -1.0;
    return switch (side) {
      PanelEdge.bottom => Alignment(along, 1),
      PanelEdge.left => Alignment(-1, along),
      PanelEdge.right => Alignment(1, along),
      _ => Alignment(along, -1),
    };
  }

  /// Which way it moves as it opens: away from the bar.
  Offset get away => switch (side) {
    PanelEdge.bottom => const Offset(0, -1),
    PanelEdge.left => const Offset(1, 0),
    PanelEdge.right => const Offset(-1, 0),
    _ => const Offset(0, 1),
  };
}

/// A menu of the strip: the theme's floating panel, headed by whose it is.
/// It opens in the quick time on the entering curve, from 0.96 and a third
/// of a unit nearer the bar, and fades out in three fifths of that.
class StripMenu extends StatelessWidget {
  const StripMenu({
    super.key,
    required this.anchor,
    required this.opening,
    required this.label,
    required this.onClose,
    required this.focus,
    required this.children,
  });

  final StripMenuAnchor anchor;

  /// 0 closed, 1 open; its reverse only fades.
  final Animation<double> opening;
  final String label;
  final VoidCallback onClose;
  final FocusScopeNode focus;
  final List<Widget> children;

  static const double _from = 0.96;

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    final theme = look.theme;
    final corners = BorderRadius.circular(look.radius);
    final fill = theme.tokens.states.opaqueTiers
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              look.colors.panelBackground.withValues(alpha: 1),
              look.colors.panelBackgroundBottom.withValues(alpha: 1),
            ],
          )
        : theme.panelGradient(
            look.colors.panelBackground,
            look.colors.panelBackgroundBottom,
          );
    final panel = ShellFloating(
      borderRadius: corners,
      opacity: opening,
      child: ShellBackdropBlur(
        blur: fill.colors.any((color) => color.a < 1),
        // The glass and what is on it fade apart, or the glass would sample
        // the fade instead of the desktop.
        separateChild: true,
        borderRadius: corners,
        opacity: opening,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: fill,
            borderRadius: corners,
            border: theme.floatingBorder(look.density),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: look.space.xl * 9,
              maxWidth: look.space.xl * 15,
            ),
            child: IntrinsicWidth(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(vertical: look.space.panelPad),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return CustomSingleChildLayout(
      delegate: _MenuPlace(anchor, look.menuGap),
      child: AnimatedBuilder(
        animation: opening,
        builder: (context, child) {
          final leaving = opening.status == AnimationStatus.reverse;
          final t = leaving ? 1.0 : opening.value;
          return Transform.translate(
            offset: anchor.away * (-look.space.unit / 3 * (1 - t)),
            child: Transform.scale(
              scale: _from + (1 - _from) * t,
              alignment: anchor.origin,
              child: child,
            ),
          );
        },
        child: ShellInputRegion(
          debugLabel: 'Top bar menu',
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): onClose,
            },
            child: FocusScope(
              node: focus,
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: label,
                child: panel,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuPlace extends SingleChildLayoutDelegate {
  const _MenuPlace(this.anchor, this.gap);

  final StripMenuAnchor anchor;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final StripMenuAnchor(:area, :item, :side) = anchor;
    final room = switch (side) {
      PanelEdge.bottom => Size(area.width, item.top - area.top),
      PanelEdge.left => Size(area.right - item.right, area.height),
      PanelEdge.right => Size(item.left - area.left, area.height),
      _ => Size(area.width, area.bottom - item.bottom),
    };
    return BoxConstraints.loose(
      Size(
        math.max(0, room.width - 2 * gap),
        math.max(0, room.height - 2 * gap),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final StripMenuAnchor(:area, :item, :side) = anchor;
    // Its edge on the part's, or on the part's other edge where that would
    // leave the output.
    double along(
      double start,
      double end,
      double length,
      double low,
      double high,
      bool fromEnd,
    ) {
      final first = fromEnd ? end - length : start;
      final other = fromEnd ? start : end - length;
      final fits = first >= low + gap && first + length <= high - gap;
      return (fits ? first : other).clamp(
        low + gap,
        math.max(low + gap, high - gap - length),
      );
    }

    final x = along(
      item.left,
      item.right,
      child.width,
      area.left,
      area.right,
      anchor.textDirection == TextDirection.rtl,
    );
    final y = along(
      item.top,
      item.bottom,
      child.height,
      area.top,
      area.bottom,
      false,
    );
    return switch (side) {
      PanelEdge.bottom => Offset(x, item.top - gap - child.height),
      PanelEdge.left => Offset(item.right + gap, y),
      PanelEdge.right => Offset(item.left - gap - child.width, y),
      _ => Offset(x, item.bottom + gap),
    };
  }

  @override
  bool shouldRelayout(_MenuPlace oldDelegate) =>
      oldDelegate.anchor.item != anchor.item ||
      oldDelegate.anchor.area != anchor.area ||
      oldDelegate.anchor.side != anchor.side ||
      oldDelegate.anchor.textDirection != anchor.textDirection ||
      oldDelegate.gap != gap;
}

/// A menu's first line: whose it is, and what it says now.
class StripMenuOwner extends StatelessWidget {
  const StripMenuOwner(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: look.space.inset,
        vertical: look.space.panelPad,
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: look.detail.copyWith(color: look.colors.textTertiary),
      ),
    );
  }
}

/// One option of a menu, or one readout when it has nothing to do.
class StripMenuRow extends StatelessWidget {
  const StripMenuRow({
    super.key,
    required this.name,
    this.glyph,
    this.value,
    this.quiet = false,
    this.picked,
    this.label,
    this.enabled = true,
    this.onPressed,
  });

  final String name;
  final IconData? glyph;

  /// A readout beside its name, both in one size.
  final String? value;

  /// The name in the third ink.
  final bool quiet;

  /// For one of a list to pick from: a check at the end marks it.
  final bool? picked;

  /// What a screen reader says; the name without one.
  final String? label;
  final bool enabled;

  /// Null makes it a readout.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    final colors = look.colors;
    final readout = onPressed == null;
    final row = StripMenuRowFace(
      leading: glyph == null
          ? null
          : ShellIcon(glyph, size: look.glyph, color: colors.textSecondary),
      name: name,
      style: (readout ? look.text : look.option).copyWith(
        color: quiet || (readout && value != null) ? colors.textTertiary : null,
      ),
      trailing: value != null
          ? Text(value!, style: look.text)
          : picked == null
          ? null
          : SizedBox(
              width: look.glyph,
              child: picked!
                  ? ShellIcon(
                      Icons.check_outlined,
                      size: look.glyph,
                      color: colors.textPrimary,
                    )
                  : null,
            ),
    );
    if (readout) {
      return Semantics(
        container: true,
        label: label ?? [name, ?value].join(' '),
        excludeSemantics: true,
        child: row,
      );
    }
    return StripPressable(
      label: label ?? name,
      checked: picked,
      onPressed: enabled ? onPressed : null,
      child: row,
    );
  }
}

/// A row's words and marks at the panel's insets, as tall as its content
/// with room above and below.
class StripMenuRowFace extends StatelessWidget {
  const StripMenuRowFace({
    super.key,
    required this.name,
    required this.style,
    this.leading,
    this.trailing,
  });

  final String name;
  final TextStyle style;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final look = StripLook.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: StripLook.optionHeight),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: look.space.inset,
          vertical: look.space.sm,
        ),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              leading,
              SizedBox(width: look.space.gapGlyph),
            ],
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (trailing case final trailing?) ...[
              SizedBox(width: look.space.gapGlyph),
              trailing,
            ],
          ],
        ),
      ),
    );
  }
}
