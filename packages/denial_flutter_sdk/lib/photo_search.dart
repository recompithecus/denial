/// Local photo search: the client of the photo index service
/// (org.denialwm.PhotoSearch1), its typing rules, freedesktop thumbnails
/// and "Open with…" through the desktop portal.
library;

import 'package:dbus/dbus.dart';

import 'src/photo_search/photo_search_service.dart';

export 'src/photo_search/photo_open_with.dart';
export 'src/photo_search/photo_search_controller.dart';
export 'src/photo_search/photo_search_models.dart';
export 'src/photo_search/photo_search_service.dart'
    show DBusPhotoSearchService, PhotoSearchService;
export 'src/photo_search/photo_thumbnails.dart'
    show PhotoThumbnails, pngText, withPngText;

/// The service on the session bus, or null when it is not installed (other
/// Denial users), which leaves the drawer as it was.
Future<PhotoSearchService?> openSessionPhotoSearch() async {
  final DBusClient client;
  try {
    client = DBusClient.session();
  } on Object {
    return null;
  }
  if (!await DBusPhotoSearchService.installed(client)) {
    await client.close();
    return null;
  }
  return DBusPhotoSearchService(client, ownsClient: true);
}
