import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:flutter/widgets.dart';

import '../widgets/home_drawer_metrics.dart';
import '../widgets/home_drawer_results.dart';
import 'home_drawer_photo_tiles.dart';

/// What the photos under a search show, decided from the service's answer
/// alone: no widgets, so it is tested as it is.
@immutable
class PhotoSection {
  const PhotoSection({
    this.photos = const [],
    this.more = 0,
    this.closest = const [],
    this.places = 0,
    this.dimmed = false,
    this.line,
  });

  /// Clear hits shown, best first.
  final List<PhotoHit> photos;

  /// Clear hits behind "+N".
  final int more;

  /// The nearest photos when none clearly fits.
  final List<PhotoHit> closest;

  /// Empty places while a slow first answer is on its way.
  final int places;

  /// An older answer shows while the new one comes.
  final bool dimmed;

  /// The quiet index line, if any.
  final String? line;

  bool get isEmpty =>
      photos.isEmpty && closest.isEmpty && places == 0 && line == null;

  /// The photo Enter opens: the best clear one, when it is not stale.
  PhotoHit? get enterTarget => dimmed || photos.isEmpty ? null : photos.first;

  /// [results] as the drawer shows them: [gone] photos left out, at most
  /// [HomeDrawerPhotoMetrics.shown] clear ones unless [expanded] (eight and
  /// "+N"), closest ones at most six, or three when [appsFound], and
  /// [columns] empty places while late.
  static PhotoSection of(
    PhotoResults results, {
    required Set<String> gone,
    required bool expanded,
    required bool appsFound,
    required int columns,
    String? line,
  }) {
    if (results.asked == null) return const PhotoSection();
    final hits = [
      for (final hit in results.hits)
        if (!gone.contains(hit.path)) hit,
    ];
    final closest = results.answer?.closest ?? false;
    if (closest) {
      return PhotoSection(
        closest: hits.take(appsFound ? 3 : 6).toList(),
        dimmed: results.pending,
        line: line,
      );
    }
    const shown = HomeDrawerPhotoMetrics.shown;
    final cut = !expanded && hits.length > shown;
    return PhotoSection(
      photos: cut ? hits.sublist(0, shown - 1) : hits,
      more: cut ? hits.length - (shown - 1) : 0,
      places: results.late && hits.isEmpty ? columns : 0,
      dimmed: results.pending,
      line: line,
    );
  }
}

/// The photo slivers of a search, in the order of a list that runs from
/// the field up: the line after the apps, the index line, the photos, and
/// above the closest ones their label.
List<Widget> photoSlivers(
  BuildContext context, {
  required PhotoSection section,
  required double edge,
  required double width,
  required bool afterApps,
  required int appColumns,
  required double appTileWidth,
  required PhotoThumbnailRequests thumbnails,
  required void Function(PhotoHit hit, BuildContext tile) onOpen,
  required VoidCallback onMore,
  GlobalKey? enterKey,
  double? room,
  double? lineGap,
}) {
  if (section.isEmpty) return const [];
  final metrics = HomeDrawerPhotoMetrics.of(context);
  final drawer = HomeDrawerMetrics.of(context);
  final sides = EdgeInsets.symmetric(horizontal: edge);
  final l10n = context.l10n;
  final enter = section.enterTarget;
  Widget tile(PhotoHit hit) => Builder(
    key: hit == enter ? enterKey : ValueKey('photo:${hit.path}'),
    builder: (tileContext) => HomeDrawerPhotoTile(
      hit: hit,
      thumbnail: thumbnails.of(hit.path),
      enterTarget: hit == enter && !afterApps,
      dimmed: section.dimmed,
      onTap: () => onOpen(hit, tileContext),
    ),
  );
  final columns = metrics.columnsFor(width - 2 * edge, room: room);
  final photoGrid = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    mainAxisSpacing: metrics.gap,
    crossAxisSpacing: metrics.gap,
  );
  final slivers = <Widget>[
    if (afterApps)
      SliverPadding(
        padding: sides,
        sliver: SliverToBoxAdapter(
          child: lineGap == null || lineGap == drawer.sectionGap
              ? const HomeDrawerSectionLine()
              : Padding(
                  padding: EdgeInsets.symmetric(vertical: lineGap),
                  child: const HomeDrawerSectionLine(gap: 0),
                ),
        ),
      ),
    // Under the photos it names (the list runs up): its space is above it.
    if (section.line case final line?)
      SliverPadding(
        padding: sides.copyWith(top: drawer.labelBelow),
        sliver: SliverToBoxAdapter(child: HomeDrawerPhotoNote(line)),
      ),
  ];
  if (section.photos.isNotEmpty || section.places > 0) {
    final count = section.photos.length + (section.more > 0 ? 1 : 0);
    slivers.add(
      SliverPadding(
        padding: sides,
        sliver: SliverGrid(
          gridDelegate: photoGrid,
          delegate: SliverChildBuilderDelegate((context, index) {
            if (section.places > 0) return const HomeDrawerPhotoPlace();
            if (index < section.photos.length) {
              return tile(section.photos[index]);
            }
            return HomeDrawerMoreTile(
              count: section.more,
              label: l10n.homeDrawerMorePhotos(section.more),
              tier: 1,
              onTap: onMore,
            );
          }, childCount: section.places > 0 ? section.places : count),
        ),
      ),
    );
  }
  if (section.closest.isNotEmpty) {
    // With an app as the answer they keep to the app grid's tiles, quieter.
    final small = afterApps;
    slivers.addAll([
      SliverPadding(
        padding: sides,
        sliver: SliverGrid(
          gridDelegate: small
              ? SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: appColumns,
                  crossAxisSpacing: drawer.columnGap,
                  mainAxisExtent: appTileWidth,
                )
              : photoGrid,
          delegate: SliverChildBuilderDelegate(
            (context, index) => tile(section.closest[index]),
            childCount: section.closest.length,
          ),
        ),
      ),
      SliverPadding(
        padding: sides.copyWith(bottom: drawer.labelBelow),
        sliver: SliverToBoxAdapter(
          child: HomeDrawerPhotoNote(
            l10n.homeDrawerClosestMatches,
            header: true,
          ),
        ),
      ),
    ]);
  }
  return slivers;
}
