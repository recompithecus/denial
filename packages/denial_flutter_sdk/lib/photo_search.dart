/// Local photo search: the client of the photo index service
/// (org.denialwm.PhotoSearch1), its typing rules, freedesktop thumbnails
/// and "Open with…" through the desktop portal.
library;

import 'package:dbus/dbus.dart';
import 'package:intl/intl.dart';

import 'src/photo_search/photo_open_with.dart';
import 'src/photo_search/photo_search_service.dart';

export 'src/photo_search/photo_open_with.dart';
export 'src/photo_search/photo_search_controller.dart';
export 'src/photo_search/photo_search_models.dart';
export 'src/photo_search/photo_search_service.dart'
    show DBusPhotoSearchService, PhotoSearchService;
export 'src/photo_search/photo_thumbnails.dart'
    show PhotoThumbnails, pngText, withPngText;

/// A photo's day in [locale], as a preview shows it ("22 Dec 2026").
String photoDay(DateTime when, String locale) {
  try {
    return DateFormat.yMMMd(locale).format(when);
  } on Object {
    // The locale's date symbols are not loaded: English, not nothing.
    return DateFormat.yMMMd('en').format(when);
  }
}

/// "Open with…" on the session bus, its connection made on first use and
/// kept until [close].
class SessionOpenWith {
  DBusClient? _client;

  Future<OpenWithOutcome> open(String path) async {
    try {
      _client ??= DBusClient.session();
    } on Object {
      return OpenWithOutcome.failed;
    }
    return PortalOpenWith(_client!).open(path);
  }

  Future<void> close() async => _client?.close();
}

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
