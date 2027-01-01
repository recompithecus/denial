import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the photo index service for the drawer, or answers null when it
/// is not installed; tests put a fake here.
final photoSearchOpenerProvider =
    Provider<Future<PhotoSearchService?> Function()>(
      (ref) => openSessionPhotoSearch,
    );

/// The freedesktop thumbnail cache the drawer's photo tiles read and fill.
final photoThumbnailsProvider = Provider<PhotoThumbnails>(
  (ref) => PhotoThumbnails(),
);

/// Hands a photo to the app the user picks in the desktop's chooser.
final photoOpenWithProvider =
    Provider<Future<OpenWithOutcome> Function(String path)>((ref) {
      final openWith = SessionOpenWith();
      ref.onDispose(openWith.close);
      return openWith.open;
    });
