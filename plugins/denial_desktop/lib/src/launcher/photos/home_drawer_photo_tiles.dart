import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';

import '../widgets/home_drawer_metrics.dart';
import 'photo_glyphs.dart';

/// The drawer is a dark sheet in every appearance: its photo parts take the
/// dark scheme's roles.
ShellColorScheme drawerSchemeOf(BuildContext context) =>
    HomeDrawerMetrics.colorsOf(context);

/// The photo grid's sizes, from the theme's touch unit `u`. Proposals of the
/// photo search mock-up (photo-search-mock-up, DIRECTION.md, 22 Dec 2026);
/// no theme token names them yet.
@immutable
class HomeDrawerPhotoMetrics {
  const HomeDrawerPhotoMetrics._(this._space);

  factory HomeDrawerPhotoMetrics.of(BuildContext context) =>
      HomeDrawerPhotoMetrics._(
        ShellTheme.of(context).space(ShellDensity.touch),
      );

  final ShellSpace _space;

  /// Between photos (sp-xs).
  double get gap => _space.xs;

  /// A photo is at most this wide; columns are as many as fit.
  static const double tileMaxWidth = 180;

  /// Never fewer columns than this.
  static const int minColumns = 3;

  /// Photos shown before "+N": the contract's drawer count.
  static const int shown = 9;

  /// The ring on the photo Enter opens.
  static const double ringWidth = 3;

  /// The text label's inset from the photo's corner (sp-xs).
  double get labelInset => _space.xs;

  /// The quiet index line, the label above closest matches and the text
  /// label: the theme's caption step.
  static TextStyle noteText(BuildContext context) =>
      ShellTheme.of(context).type(ShellDensity.touch).caption.style;

  /// The columns for a grid [width] wide. When the list's [room] above the
  /// apps is lower than a photo (a turned phone with the keyboard up), the
  /// plentiful width pays: more, smaller photos, so a whole row shows.
  int columnsFor(double width, {double? room}) {
    final fit = ((width + gap) / (tileMaxWidth + gap)).floor();
    var columns = fit < minColumns ? minColumns : fit;
    if (room != null && room < tileMaxWidth) {
      final side = room < minTile ? minTile : room;
      final short = ((width + gap) / (side + gap)).ceil();
      if (short > columns) columns = short;
    }
    return columns;
  }

  /// A photo is never smaller than this, however short the list.
  static const double minTile = 56;
}

/// A found photo: its thumbnail cropped square, the word a text match
/// found on it, dimmed while a newer answer is on its way, and the accent
/// ring when Enter opens it.
class HomeDrawerPhotoTile extends StatelessWidget {
  const HomeDrawerPhotoTile({
    super.key,
    required this.hit,
    required this.thumbnail,
    required this.onTap,
    this.enterTarget = false,
    this.dimmed = false,
  });

  final PhotoHit hit;
  final Future<ImageProvider?> thumbnail;
  final VoidCallback onTap;
  final bool enterTarget;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final l10n = context.l10n;
    final radius = BorderRadius.circular(
      theme.tokens.radii.nested(theme.baseRadius(ShellDensity.touch)),
    );
    final name = hit.path.split('/').last;
    final text = hit.kind == PhotoHitKind.text && hit.word.isNotEmpty;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: text
          ? l10n.homeDrawerPhotoWithText(name, hit.word)
          : l10n.homeDrawerPhoto(name),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: dimmed ? 0.45 : 1,
          duration: reduced ? Duration.zero : theme.tokens.motion.quick,
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: drawerSchemeOf(context).surfaceContainer
                      .withValues(alpha: 1),
                ),
                HomeDrawerThumbnail(thumbnail: thumbnail),
                if (text) HomeDrawerTextLabel(word: hit.word),
                if (enterTarget)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(
                        color: theme.focusLine,
                        width: HomeDrawerPhotoMetrics.ringWidth,
                      ),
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

/// A thumbnail as it arrives; nothing over the tile's fill until then.
class HomeDrawerThumbnail extends StatelessWidget {
  const HomeDrawerThumbnail({super.key, required this.thumbnail});

  final Future<ImageProvider?> thumbnail;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageProvider?>(
      future: thumbnail,
      builder: (context, snapshot) {
        final image = snapshot.data;
        if (image == null) return const SizedBox.expand();
        return Image(
          image: image,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
        );
      },
    );
  }
}

/// The word a text match found, on the photo's bottom corner.
class HomeDrawerTextLabel extends StatelessWidget {
  const HomeDrawerTextLabel({super.key, required this.word});

  final String word;

  @override
  Widget build(BuildContext context) {
    final inset = HomeDrawerPhotoMetrics.of(context).labelInset;
    final theme = ShellTheme.of(context);
    final radius = theme.tokens.radii.nested(
      theme.tokens.radii.nested(theme.baseRadius(ShellDensity.touch)),
    );
    return Positioned(
      left: inset,
      bottom: inset,
      right: inset,
      child: Align(
        alignment: AlignmentDirectional.bottomStart,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: drawerSchemeOf(context).panelBackground
                .withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 3, 8, 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PhotoGlyph(
                  PhotoGlyphShape.text,
                  size: 14,
                  color: drawerSchemeOf(context).textSecondary,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    word,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShellText.base
                        .merge(HomeDrawerPhotoMetrics.noteText(context))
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

/// "+N": the rest of a set, one tap away. [size] is the tile's square.
class HomeDrawerMoreTile extends StatelessWidget {
  const HomeDrawerMoreTile({
    super.key,
    required this.count,
    required this.label,
    required this.onTap,
    this.size,
    this.tier = 2,
  });

  final int count;
  final String label;
  final VoidCallback onTap;

  /// Null fills the tile (a photo place); else an icon-sized plate.
  final double? size;

  /// 2 beside app icons, 1 among photos.
  final int tier;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final radius = size == null
        ? theme.tokens.radii.nested(theme.baseRadius(ShellDensity.touch))
        : size! * 0.24;
    final fill = tier == 2
        ? drawerSchemeOf(context).surfaceContainerHighest
        : drawerSchemeOf(context).surfaceContainer;
    Widget plate = DecoratedBox(
      decoration: BoxDecoration(
        color: fill.withValues(alpha: 1),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(
        child: Text(
          '+$count',
          style: ShellText.base
              .merge(
                theme
                    .type(ShellDensity.touch)
                    .title
                    .style
                    .copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              )
              .copyWith(color: drawerSchemeOf(context).textSecondary),
        ),
      ),
    );
    if (size != null) {
      plate = Align(
        alignment: Alignment.topCenter,
        child: SizedBox.square(dimension: size, child: plate),
      );
    }
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: plate,
      ),
    );
  }
}

/// A place a photo will fill: while a slow first answer is on its way.
class HomeDrawerPhotoPlace extends StatelessWidget {
  const HomeDrawerPhotoPlace({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: drawerSchemeOf(context).surfaceContainer.withValues(alpha: 1),
          borderRadius: BorderRadius.circular(
            theme.tokens.radii.nested(theme.baseRadius(ShellDensity.touch)),
          ),
        ),
      ),
    );
  }
}

/// A quiet line in the caption step and tertiary ink: the index state, or
/// the label above the closest matches.
class HomeDrawerPhotoNote extends StatelessWidget {
  const HomeDrawerPhotoNote(this.text, {super.key, this.header = false});

  final String text;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final line = Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: ShellText.base
          .merge(HomeDrawerPhotoMetrics.noteText(context))
          .copyWith(color: drawerSchemeOf(context).textTertiary),
    );
    return header ? Semantics(header: true, child: line) : line;
  }
}

/// The index line for [state], or null when there is nothing to say: the
/// index first, then the text still to read.
String? photoIndexLine(BuildContext context, PhotoIndexState state) {
  final l10n = context.l10n;
  if (state.indexing) {
    return l10n.homeDrawerPhotosIndexing(state.done, state.total);
  }
  if (state.textPending > 0) {
    return state.charging
        ? l10n.homeDrawerPhotosTextReading(state.textPending)
        : l10n.homeDrawerPhotosTextAfterCharge(state.textPending);
  }
  return null;
}

/// Keeps one thumbnail request per photo while the drawer is open.
class PhotoThumbnailRequests {
  PhotoThumbnailRequests(this._thumbnails);

  final PhotoThumbnails _thumbnails;
  final _requests = <String, Future<ImageProvider?>>{};

  Future<ImageProvider?> of(String path) =>
      _requests.putIfAbsent(path, () => _thumbnails.of(path));

  void clear() => _requests.clear();
}
