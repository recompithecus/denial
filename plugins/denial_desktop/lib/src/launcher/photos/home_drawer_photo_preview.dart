import 'dart:io';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/status_bar_height.dart';
import '../../widgets/mobile_ui_metrics.dart';
import '../widgets/home_drawer_metrics.dart';
import 'home_drawer_photo_tiles.dart';
import 'photo_glyphs.dart';

/// Where a preview's parts sit in a drawer of [size]: a pure function of
/// the size. Upright: the photo over its date and two buttons by the thumb.
/// Wide (a turned phone, a desk): the photo on the left at full height,
/// the date and the buttons in a column on the right, at the bottom.
@immutable
class PhotoPreviewLayout {
  const PhotoPreviewLayout({
    required this.area,
    required this.meta,
    required this.more,
    required this.open,
    required this.wide,
  });

  factory PhotoPreviewLayout.of({
    required Size size,
    required double top,
    required double edge,
    required double gap,
    required double bottom,
    required double button,
    required double metaLine,
  }) {
    final wide = size.width > size.height * 1.2;
    if (wide) {
      final column = math.min(320.0, size.width * 0.3);
      final x = size.width - edge - column;
      final open = Rect.fromLTWH(
        x,
        size.height - 2 * gap - button,
        column,
        button,
      );
      final more = open.translate(0, -(gap / 2 + button));
      return PhotoPreviewLayout(
        area: Rect.fromLTRB(
          edge,
          top + gap / 2,
          x - gap,
          size.height - 2 * gap,
        ),
        meta: Rect.fromLTWH(
          x,
          more.top - gap - 2 * metaLine,
          column,
          2 * metaLine,
        ),
        more: more,
        open: open,
        wide: true,
      );
    }
    final y = size.height - bottom - button;
    final half = (size.width - 2 * edge - gap / 2) / 2;
    final meta = Rect.fromLTWH(
      edge,
      y - gap - metaLine,
      size.width - 2 * edge,
      metaLine,
    );
    return PhotoPreviewLayout(
      area: Rect.fromLTRB(
        edge,
        top + gap / 2,
        size.width - edge,
        meta.top - gap,
      ),
      meta: meta,
      more: Rect.fromLTWH(edge, y, half, button),
      open: Rect.fromLTWH(edge + half + gap / 2, y, half, button),
      wide: false,
    );
  }

  final Rect area;
  final Rect meta;
  final Rect more;
  final Rect open;
  final bool wide;

  /// The photo of [image] size, whole, centred in [area].
  Rect fit(Size image) {
    final k = math.min(area.width / image.width, area.height / image.height);
    return Rect.fromCenter(
      center: area.center,
      width: image.width * k,
      height: image.height * k,
    );
  }
}

/// A big preview of one photo inside the drawer's search: it grows from the
/// tile that was tapped, shows its date (and the word a text match found),
/// and offers "More like this" and "Open with…". A pull down or Back
/// shrinks it back. The photo is decoded at the screen's size, upright by
/// its EXIF orientation.
class HomeDrawerPhotoPreview extends ConsumerStatefulWidget {
  const HomeDrawerPhotoPreview({
    super.key,
    required this.hit,
    required this.from,
    required this.onClosed,
    required this.onMoreLikeThis,
    required this.onOpenWith,
  });

  final PhotoHit hit;

  /// The tapped tile, in the preview's coordinates; null grows from the
  /// middle (Enter, or a tile scrolled away).
  final Rect? from;

  /// The preview has shrunk away.
  final VoidCallback onClosed;
  final VoidCallback onMoreLikeThis;
  final VoidCallback onOpenWith;

  @override
  ConsumerState<HomeDrawerPhotoPreview> createState() =>
      HomeDrawerPhotoPreviewState();
}

class HomeDrawerPhotoPreviewState extends ConsumerState<HomeDrawerPhotoPreview>
    with SingleTickerProviderStateMixin {
  /// Grows in the theme's structural time, shrinks in its settle time.
  late final AnimationController _motion = AnimationController(vsync: this);
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _motion,
    curve: const Cubic(0.2, 0, 0, 1),
    reverseCurve: const Cubic(0.3, 0, 0.8, 0.15),
  );
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageProvider? _image;
  Size? _imageSize;
  String? _date;
  double _drag = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _readDate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = ShellTheme.of(context).tokens.motion;
    _motion
      ..duration = motion.structural
      ..reverseDuration = motion.settle;
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else if (_motion.value == 0 && !_closing) {
      _motion.forward();
    }
  }

  Future<void> _readDate() async {
    try {
      final modified = (await File(widget.hit.path).stat()).modified;
      if (!mounted) return;
      final locale = Localizations.localeOf(context).toLanguageTag();
      setState(() => _date = photoDay(modified, locale));
    } on Object {
      // A photo gone meanwhile: no date.
    }
  }

  /// The photo at the screen's size: whole decoded pictures stay out of
  /// memory.
  void _resolve(Size screen) {
    if (_image != null) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final image = ResizeImage(
      FileImage(File(widget.hit.path)),
      width: (screen.width * dpr).round(),
      height: (screen.height * dpr).round(),
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );
    _image = image;
    final stream = image.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      setState(() {
        _imageSize = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        );
      });
    }, onError: (_, _) {});
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  /// Shrinks back to the tile, then [HomeDrawerPhotoPreview.onClosed].
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 0;
    } else {
      await _motion.reverse();
    }
    if (mounted) widget.onClosed();
  }

  @override
  void dispose() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _curve.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final metrics = HomeDrawerMetrics.of(context);
    final space = theme.space(ShellDensity.touch);
    final l10n = context.l10n;
    final top =
        MediaQuery.viewPaddingOf(context).top + statusBarHeightOf(context, ref);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _resolve(size);
        final layout = PhotoPreviewLayout.of(
          size: size,
          top: top,
          edge: metrics.edgeFor(size.width),
          gap: space.m,
          bottom: MediaQuery.viewPaddingOf(context).bottom + metrics.pillArea,
          button: metrics.fieldHeight,
          metaLine: _lineOf(theme.type(ShellDensity.touch).body),
        );
        final target = _imageSize == null
            ? layout.area
            : layout.fit(_imageSize!);
        final from =
            widget.from ??
            Rect.fromCenter(
              center: target.center,
              width: target.width * 0.9,
              height: target.height * 0.9,
            );
        final radius = theme.tokens.radii.nested(
          theme.baseRadius(ShellDensity.touch),
        );
        return AnimatedBuilder(
          animation: _curve,
          builder: (context, _) {
            final k = _curve.value;
            final settled = (1 - (_drag.abs() / 600)).clamp(0.4, 1.0);
            final rect = Rect.lerp(from, target, k)!.translate(0, _drag);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (details) =>
                  setState(() => _drag = math.max(0, _drag + details.delta.dy)),
              onVerticalDragEnd: (details) {
                if (_drag > 120 || details.velocity.pixelsPerSecond.dy > 600) {
                  close();
                } else {
                  setState(() => _drag = 0);
                }
              },
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Opacity(
                      opacity: (k * 1.6).clamp(0.0, 1.0) * settled,
                      child: ColoredBox(
                        color: MobileUiMetrics.sheetBacking(theme),
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: rect,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius * (1 - k)),
                      child: _image == null
                          ? const SizedBox.expand()
                          : Image(
                              image: _image!,
                              fit: _imageSize == null
                                  ? BoxFit.cover
                                  : BoxFit.fill,
                              gaplessPlayback: true,
                              excludeFromSemantics: true,
                            ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: layout.meta,
                    child: Opacity(
                      opacity: k,
                      child: _Meta(
                        date: _date,
                        word: widget.hit.kind == PhotoHitKind.text
                            ? widget.hit.word
                            : '',
                        wide: layout.wide,
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: layout.more,
                    child: Opacity(
                      opacity: k,
                      child: _PreviewButton(
                        glyph: PhotoGlyphShape.similar,
                        label: l10n.homeDrawerMoreLikeThis,
                        onTap: widget.onMoreLikeThis,
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: layout.open,
                    child: Opacity(
                      opacity: k,
                      child: _PreviewButton(
                        glyph: PhotoGlyphShape.openWith,
                        label: l10n.homeDrawerOpenWith,
                        onTap: widget.onOpenWith,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.date, required this.word, required this.wide});

  final String? date;
  final String word;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final style = ShellText.base
        .merge(ShellTheme.of(context).type(ShellDensity.touch).body.style)
        .copyWith(color: drawerSchemeOf(context).textSecondary);
    final parts = <Widget>[
      if (date != null) Text(date!, style: style, maxLines: 1),
      if (word.isNotEmpty)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PhotoGlyph(
              PhotoGlyphShape.text,
              size: 16,
              color: drawerSchemeOf(context).textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.l10n.homeDrawerPhotoText(word),
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
    ];
    return wide
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: parts,
          )
        : Row(
            children: [
              for (final (index, part) in parts.indexed) ...[
                if (index > 0) const SizedBox(width: 16.5),
                index == parts.length - 1 ? Flexible(child: part) : part,
              ],
            ],
          );
  }
}

/// A preview action: a pill in the field's tier, glyph and words.
class _PreviewButton extends StatefulWidget {
  const _PreviewButton({
    required this.glyph,
    required this.label,
    required this.onTap,
  });

  final PhotoGlyphShape glyph;
  final String label;
  final VoidCallback onTap;

  @override
  State<_PreviewButton> createState() => _PreviewButtonState();
}

class _PreviewButtonState extends State<_PreviewButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final fill = _down
        ? drawerSchemeOf(context).surfaceContainer
        : drawerSchemeOf(context).surfaceContainerHighest;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: fill.withValues(alpha: 1),
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PhotoGlyph(
                  widget.glyph,
                  color: drawerSchemeOf(context).textSecondary,
                ),
                const SizedBox(width: 11),
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShellText.base
                        .merge(
                          ShellTheme.of(context)
                              .type(ShellDensity.touch)
                              .title
                              .style,
                        )
                        .copyWith(color: drawerSchemeOf(context).panelText),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One line of [step]'s text, in lp.
double _lineOf(ShellTypeStep step) => step.size * (step.height ?? 1.3);
