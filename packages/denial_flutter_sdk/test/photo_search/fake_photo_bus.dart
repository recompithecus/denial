import 'dart:io';

import 'package:dbus/dbus.dart';

/// A stand-in org.denialwm.PhotoSearch1 on a private bus, answering as the
/// contract says, for the client's tests.
class FakePhotoSearchObject extends DBusObject {
  FakePhotoSearchObject()
    : super(DBusObjectPath('/org/denialwm/PhotoSearch1'));

  /// Search answers by query text; anything else answers ok with no hits.
  final Map<String, (String, List<(String, double, String, String)>)> answers =
      {};
  final List<String> calls = [];
  (int, int, int, bool) state = (10, 12, 3, false);

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != 'org.denialwm.PhotoSearch1') {
      return DBusMethodErrorResponse.unknownInterface();
    }
    calls.add(call.name);
    DBusValue hits(List<(String, double, String, String)> list) => DBusArray(
      DBusSignature('(sdss)'),
      [
        for (final (path, score, kind, word) in list)
          DBusStruct([
            DBusString(path),
            DBusDouble(score),
            DBusString(kind),
            DBusString(word),
          ]),
      ],
    );
    switch (call.name) {
      case 'Search':
      case 'Similar':
        final key = call.values[0].asString();
        final (status, list) =
            answers[key] ?? ('ok', const <(String, double, String, String)>[]);
        return DBusMethodSuccessResponse([DBusString(status), hits(list)]);
      case 'State':
        final (done, total, pending, charging) = state;
        return DBusMethodSuccessResponse([
          DBusUint32(done),
          DBusUint32(total),
          DBusUint32(pending),
          DBusBoolean(charging),
        ]);
      case 'Cancel':
        return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }

  Future<void> changed() =>
      emitSignal('org.denialwm.PhotoSearch1', 'Changed');
}

/// A private bus in a temporary folder, its server, and a cleanup.
Future<(DBusServer, DBusAddress, Directory)> privateBus() async {
  final dir = await Directory.systemTemp.createTemp('photo-bus');
  final server = DBusServer();
  final address = await server.listenAddress(
    DBusAddress.unix(dir: dir),
  );
  return (server, address, dir);
}
