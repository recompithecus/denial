import 'dart:async';
import 'dart:io';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/reference_shell_controller.dart';
import '../home_drawer_search.dart';
import 'home_drawer_photo_preview.dart';
import 'home_drawer_photo_slivers.dart';
import 'home_drawer_photo_tiles.dart';
import 'photo_search_providers.dart';

/// A step the drawer's search went into: a photo's preview, or the photos
/// like one. Back leaves the newest.
sealed class PhotoStep {
  const PhotoStep(this.hit);
  final PhotoHit hit;
}

final class PreviewStep extends PhotoStep {
  const PreviewStep(super.hit, this.from);

  /// The tile it grew from, in the drawer's coordinates.
  final Rect? from;
}

final class LikeThisStep extends PhotoStep {
  const LikeThisStep(super.hit, this.words);

  /// What the field held before; it comes back when this step is left.
  final String words;
}

/// The app drawer's photo search: asks the photo index service as the field
/// changes, shows what it finds under the apps, a photo's preview, More
/// like this, and Open with. Without the service it does nothing at all,
/// and the drawer is as it was.
mixin HomeDrawerPhotoSearch<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  /// The drawer's search field and its apps.
  HomeDrawerSearch get drawerSearch;

  /// The drawer's list, scrolled back to the field when results change.
  ScrollController get drawerScroll;

  /// The box the preview is laid out in.
  GlobalKey get drawerStackKey;

  void hideDrawerKeyboard();

  /// Closes the drawer, as an app that opened does.
  void closeDrawer();

  late final PhotoSearchController photos;
  late final PhotoThumbnailRequests photoThumbnails;
  ProviderSubscription<bool>? _locked;

  /// Steps into the search, newest last.
  final List<PhotoStep> photoSteps = [];

  /// Photos found gone since the search: left out.
  final Set<String> _gone = {};
  bool photosExpanded = false;
  bool _opening = false;
  String _query = '';
  final previewKey = GlobalKey<HomeDrawerPhotoPreviewState>();
  final enterPhotoKey = GlobalKey(debugLabel: 'home-drawer-enter-photo');

  /// The service is there: photos join the search.
  bool get photosOn => photos.available == true;

  /// More like this shows: the field holds its photo.
  LikeThisStep? get likeThis => photoSteps.whereType<LikeThisStep>().lastOrNull;

  /// The preview on top, if one is.
  PreviewStep? get preview => switch (photoSteps.lastOrNull) {
    final PreviewStep step => step,
    _ => null,
  };

  void initPhotoSearch() {
    photos = PhotoSearchController(ref.read(photoSearchOpenerProvider))
      ..addListener(_photosChanged);
    photoThumbnails = PhotoThumbnailRequests(ref.read(photoThumbnailsProvider));
    _locked = ref.listenManual(
      referenceShellProvider.select((state) => state.locked),
      // Never from the lock screen.
      (_, locked) => photos.enabled = !locked,
      fireImmediately: true,
    );
    unawaited(photos.start());
  }

  void disposePhotoSearch() {
    _locked?.close();
    photos
      ..removeListener(_photosChanged)
      ..dispose();
  }

  void _photosChanged() {
    if (mounted) setState(() {});
  }

  /// The field changed: typing leaves More like this.
  void photoQueryChanged() {
    final text = drawerSearch.controller.text;
    if (text == _query) return;
    _query = text;
    photosExpanded = false;
    if (likeThis != null) {
      // More like this empties the field to hold its photo.
      if (text.isEmpty) return;
      photoSteps.clear();
    }
    photos.query(text);
  }

  /// The drawer closed: everything forgotten.
  void endPhotoSearch() {
    photoSteps.clear();
    _gone.clear();
    _query = '';
    photosExpanded = false;
    photos.clear();
    photoThumbnails.clear();
  }

  /// What the photos show now, for [columns] places in a row.
  PhotoSection photoSection(
    BuildContext context, {
    required bool appsFound,
    required int columns,
  }) {
    if (!photosOn) return const PhotoSection();
    final results = photos.results;
    return PhotoSection.of(
      results,
      gone: _gone,
      expanded: photosExpanded,
      appsFound: appsFound,
      columns: columns,
      // With the models busy or missing the index does not move: a line
      // about its progress would not be true.
      line: results.asked == null || (results.answer?.status.textOnly ?? false)
          ? null
          : photoIndexLine(context, photos.indexState),
    );
  }

  /// The words when a search finds nothing: "No apps or photos found" only
  /// when the service answered and has no photos at all; otherwise today's.
  String? nothingFoundText(BuildContext context) {
    final answer = photos.results.answer;
    if (!photosOn || answer == null || photos.results.pending) return null;
    return answer.status == PhotoSearchStatus.ok
        ? context.l10n.homeDrawerNothingFound
        : null;
  }

  /// Photos are still on their way: "nothing found" waits for them.
  bool get photosPending => photosOn && photos.results.pending;

  /// Opens [hit]'s preview, growing from [tile]; a photo gone since the
  /// search leaves the results quietly.
  Future<void> openPhoto(PhotoHit hit, BuildContext? tile) async {
    final from = tile == null ? null : _rectIn(tile);
    if (!await File(hit.path).exists()) {
      if (mounted) setState(() => _gone.add(hit.path));
      return;
    }
    if (!mounted) return;
    hideDrawerKeyboard();
    setState(() => photoSteps.add(PreviewStep(hit, from)));
  }

  /// Enter with no app or plugin result: the best clear photo, if any.
  bool openEnterPhoto(PhotoSection section) {
    final hit = section.enterTarget;
    if (hit == null) return false;
    unawaited(openPhoto(hit, enterPhotoKey.currentContext));
    return true;
  }

  Rect? _rectIn(BuildContext tile) {
    final box = tile.findRenderObject();
    final stack = drawerStackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || stack is! RenderBox || !box.hasSize) return null;
    final origin = box.localToGlobal(Offset.zero, ancestor: stack);
    return origin & box.size;
  }

  void showMorePhotos() => setState(() => photosExpanded = true);

  /// More like this: photos like the previewed one, the field holding it.
  void moreLikeThis() {
    final step = preview;
    if (step == null) return;
    setState(() {
      photoSteps.add(LikeThisStep(step.hit, drawerSearch.controller.text));
      photosExpanded = false;
    });
    drawerSearch.controller.clear();
    photos.similar(step.hit.path);
    if (drawerScroll.hasClients) drawerScroll.jumpTo(0);
  }

  /// The clear button in the field: back to the words typed.
  void leaveLikeThis() {
    final first = photoSteps.whereType<LikeThisStep>().firstOrNull;
    setState(photoSteps.clear);
    _restore(first?.words ?? '');
  }

  /// The field holds [words] again, and its results come back.
  void _restore(String words) {
    if (drawerSearch.controller.text == words) {
      photos.query(words);
    } else {
      drawerSearch.controller.text = words;
    }
  }

  /// "Open with…": the desktop's chooser; one at a time. An app that opens
  /// it closes the drawer; Cancel leaves the preview as it is.
  Future<void> openWith() async {
    final step = preview;
    if (step == null || _opening) return;
    _opening = true;
    final OpenWithOutcome outcome;
    try {
      outcome = await ref.read(photoOpenWithProvider)(step.hit.path);
    } finally {
      _opening = false;
    }
    if (!mounted) return;
    switch (outcome) {
      case OpenWithOutcome.opened:
        closeDrawer();
      case OpenWithOutcome.missing:
        _drop(step);
      case OpenWithOutcome.ended when !File(step.hit.path).existsSync():
        _drop(step);
      case OpenWithOutcome.cancelled ||
          OpenWithOutcome.ended ||
          OpenWithOutcome.failed:
        break;
    }
  }

  /// A photo gone: its preview closes and its tile leaves, quietly.
  void _drop(PreviewStep step) {
    setState(() {
      _gone.add(step.hit.path);
      photoSteps.remove(step);
    });
  }

  /// Back inside the photo search; false when it has nothing to leave.
  bool photoBack() {
    final step = photoSteps.lastOrNull;
    switch (step) {
      case null:
        return false;
      case PreviewStep():
        final state = previewKey.currentState;
        if (state != null) {
          unawaited(state.close());
        } else {
          setState(() => photoSteps.removeLast());
        }
      case LikeThisStep():
        // Back to the preview it came from, over the photos before it.
        setState(() => photoSteps.removeLast());
        final below = likeThis;
        if (below != null) {
          photos.similar(below.hit.path);
        } else {
          _restore(step.words);
        }
    }
    return true;
  }

  /// The preview over the drawer, when one is open.
  Widget? photoPreviewLayer() {
    final step = preview;
    if (step == null) return null;
    return HomeDrawerPhotoPreview(
      key: previewKey,
      hit: step.hit,
      from: step.from,
      onClosed: () {
        if (mounted) setState(() => photoSteps.remove(step));
      },
      onMoreLikeThis: moreLikeThis,
      onOpenWith: () => unawaited(openWith()),
    );
  }

  /// The photo More like this started from, small, for the field.
  Widget? likeThisChip(BuildContext context) {
    final step = likeThis;
    if (step == null) return null;
    final theme = ShellTheme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(
        theme.tokens.radii.nested(
          theme.tokens.radii.nested(theme.baseRadius(ShellDensity.touch)),
        ),
      ),
      child: SizedBox.square(
        dimension: 36,
        child: HomeDrawerThumbnail(
          thumbnail: photoThumbnails.of(step.hit.path),
        ),
      ),
    );
  }
}
