import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'fake_photo_bus.dart';

/// org.freedesktop.portal.Desktop's OpenURI, as far as OpenFile goes: it
/// reads the descriptor, then answers [code] on the request.
class _Portal extends DBusObject {
  _Portal(this.bus) : super(DBusObjectPath('/org/freedesktop/portal/desktop'));

  final DBusClient bus;
  int code = 0;
  final List<String> read = [];
  final List<Map<String, Object?>> options = [];

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.name != 'OpenFile') return DBusMethodErrorResponse.unknownMethod();
    final fd = call.values[1] as DBusUnixFd;
    final file = fd.handle.toFile();
    read.add(String.fromCharCodes(file.readSync(64)));
    file.closeSync();
    final opts = call.values[2].asStringVariantDict();
    options.add(opts.map((key, value) => MapEntry(key, value.toNative())));
    final sender = call.sender!.substring(1).replaceAll('.', '_');
    final token = opts['handle_token']!.asString();
    final request = DBusObjectPath(
      '/org/freedesktop/portal/desktop/request/$sender/$token',
    );
    // The answer comes after the reply, as the real portal's does.
    Timer(const Duration(milliseconds: 20), () async {
      await bus.emitSignal(
        path: request,
        interface: 'org.freedesktop.portal.Request',
        name: 'Response',
        values: [DBusUint32(code), DBusDict.stringVariant({})],
      );
    });
    return DBusMethodSuccessResponse([request]);
  }
}

void main() {
  late DBusServer server;
  late DBusClient portalBus;
  late DBusClient shellBus;
  late _Portal portal;
  late Directory dir;

  setUp(() async {
    final (s, address, _) = await privateBus();
    server = s;
    portalBus = DBusClient(address);
    shellBus = DBusClient(address);
    portal = _Portal(portalBus);
    await portalBus.registerObject(portal);
    await portalBus.requestName('org.freedesktop.portal.Desktop');
    dir = Directory.systemTemp.createTempSync('open-with');
  });

  tearDown(() async {
    await shellBus.close();
    await portalBus.close();
    await server.close();
    dir.deleteSync(recursive: true);
  });

  String photo(String content) {
    final path = p.join(dir.path, 'IMG_1.jpg');
    File(path).writeAsStringSync(content);
    return path;
  }

  test(
    'the file goes to the portal as a descriptor, ask=true, read-only',
    () async {
      final outcome = await PortalOpenWith(shellBus).open(photo('jpeg bytes'));
      expect(outcome, OpenWithOutcome.opened);
      expect(portal.read, ['jpeg bytes']);
      expect(portal.options.single['ask'], isTrue);
      expect(portal.options.single.containsKey('writable'), isFalse);
    },
  );

  test(
    'Cancel in the chooser answers cancelled; an ended request ended',
    () async {
      portal.code = 1;
      expect(
        await PortalOpenWith(shellBus).open(photo('x')),
        OpenWithOutcome.cancelled,
      );
      portal.code = 2;
      expect(
        await PortalOpenWith(shellBus).open(photo('x')),
        OpenWithOutcome.ended,
      );
    },
  );

  test('a photo deleted since the search never reaches the portal', () async {
    final outcome = await PortalOpenWith(shellBus)
        .open(p.join(dir.path, 'gone.jpg'));
    expect(outcome, OpenWithOutcome.missing);
    expect(portal.read, isEmpty);
  });

  test('the shell closes its descriptor after every outcome', () async {
    final path = photo('x');
    final opened = <RandomAccessFile>[];
    final openWith = PortalOpenWith(
      shellBus,
      openFile: (path) async => opened.last..toString(),
    );
    for (final code in [0, 1, 2]) {
      portal.code = code;
      opened.add(File(path).openSync());
      await openWith.open(path);
      // A closed file throws on any use.
      expect(
        () => opened.last.positionSync(),
        throwsA(isA<FileSystemException>()),
        reason: 'after response $code',
      );
    }
    await portalBus.releaseName('org.freedesktop.portal.Desktop');
    opened.add(File(path).openSync());
    expect(await openWith.open(path), OpenWithOutcome.failed);
    expect(
      () => opened.last.positionSync(),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('without a portal it fails, quietly', () async {
    await portalBus.releaseName('org.freedesktop.portal.Desktop');
    expect(
      await PortalOpenWith(shellBus).open(photo('x')),
      OpenWithOutcome.failed,
    );
  });
}
