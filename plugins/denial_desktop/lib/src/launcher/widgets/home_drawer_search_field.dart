import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:material_ui/material_ui.dart';

import '../home_drawer_search.dart';
import 'home_drawer_metrics.dart';

/// The search field at the top of the app drawer: a pill in the control
/// tier with a search glyph, the words typed, and a clear button once
/// something is typed. A tap focuses it and brings up the keyboard; the
/// drawer opening never does.
class HomeDrawerSearchField extends StatelessWidget {
  const HomeDrawerSearchField({
    super.key,
    required this.search,
    required this.onSubmit,
  });

  final HomeDrawerSearch search;

  /// Enter: opens the first thing found.
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final metrics = HomeDrawerMetrics.of(context);
    final ink = HomeDrawerMetrics.colorsOf(context).panelText;
    final textStyle = ShellText.base
        .merge(metrics.fieldText)
        .copyWith(color: ink);
    return Semantics(
      textField: true,
      label: l10n.desktopSearchApplications,
      child: SizedBox(
        height: metrics.fieldHeight,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: HomeDrawerMetrics.colorsOf(context).surfaceContainerHighest
                .withValues(alpha: 1),
            shape: const StadiumBorder(),
          ),
          child: Row(
            children: [
              SizedBox(width: metrics.fieldInset),
              _Glyph(
                _GlyphShape.search,
                color: HomeDrawerMetrics.colorsOf(context).textSecondary,
              ),
              SizedBox(width: metrics.glyphGap),
              Expanded(
                child: ListenableBuilder(
                  listenable: search.controller,
                  builder: (context, field) => Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      if (search.controller.text.isEmpty)
                        IgnorePointer(
                          child: Text(
                            l10n.desktopSearchApplications,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle.copyWith(
                              color: HomeDrawerMetrics.colorsOf(context)
                                  .textTertiary,
                              fontWeight: metrics.placeholderWeight,
                            ),
                          ),
                        ),
                      field!,
                    ],
                  ),
                  child: KeyboardOnTap(
                    focusNode: search.focus,
                    child: EditableText(
                      controller: search.controller,
                      focusNode: search.focus,
                      mouseCursor: ShellMouseCursors.text,
                      maxLines: 1,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.search,
                      onEditingComplete: () {},
                      onSubmitted: (_) => onSubmit(),
                      style: textStyle,
                      cursorColor: ink,
                      backgroundCursorColor: HomeDrawerMetrics.colorsOf(context)
                          .textSecondary,
                      selectionColor: ink.withValues(
                        alpha: context.shellTokens.states.veil,
                      ),
                    ),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: search.controller,
                builder: (context, _) => search.controller.text.isEmpty
                    ? SizedBox(width: metrics.fieldInset)
                    : _ClearButton(
                        label: l10n.desktopClearApplicationSearch,
                        onTap: search.clear,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('home-drawer-search-clear'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: HomeDrawerMetrics.of(context).clearTarget,
          child: Center(
            child: _Glyph(
              _GlyphShape.clear,
              color: HomeDrawerMetrics.colorsOf(context).textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

enum _GlyphShape { search, clear }

/// A glyph of the shell's outline family: drawn on a 24-unit grid with a
/// 1.75-unit round stroke, as the keyboard draws its own.
class _Glyph extends StatelessWidget {
  const _Glyph(this.shape, {required this.color});

  final _GlyphShape shape;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final size = HomeDrawerMetrics.of(context).glyph;
    return ExcludeSemantics(
      child: ShellMeaningIcon(
        switch (shape) {
          _GlyphShape.search => 'search',
          _GlyphShape.clear => 'close',
        },
        size: size,
        color: color,
        orElse: CustomPaint(
          size: Size.square(size),
          painter: _GlyphPainter(shape, color),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.shape, this.color);

  final _GlyphShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 24;
    canvas.scale(unit);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (shape) {
      case _GlyphShape.search:
        // Lucide's search: a lens of radius 8 at (11, 11) and a handle.
        canvas
          ..drawCircle(const Offset(11, 11), 8, pen)
          ..drawLine(const Offset(16.7, 16.7), const Offset(21, 21), pen);
      case _GlyphShape.clear:
        canvas
          ..drawLine(const Offset(6, 6), const Offset(18, 18), pen)
          ..drawLine(const Offset(18, 6), const Offset(6, 18), pen);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.shape != shape || old.color != color;
}
