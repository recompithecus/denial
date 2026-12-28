import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// A PNG of [width] × [height], as a photo stand-in.
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xff3366cc),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

Future<Uint8List> _bytesOf(ImageProvider provider) async => switch (provider) {
  MemoryImage(:final bytes) => bytes,
  FileImage(:final file) => file.readAsBytes(),
  _ => throw StateError('unexpected $provider'),
};

void main() {
  test('URI and cache path follow the freedesktop thumbnail spec', () {
    // The spec's own example.
    expect(
      PhotoThumbnails.cachePathOf('/c', 'file:///home/jens/photos/me.png'),
      '/c/thumbnails/large/c6ee772d9e49320e97ec29a7eb5b1697.png',
    );
    expect(
      PhotoThumbnails.uriOf('/home/u/Pictures/Ein Bild (1).jpg'),
      'file:///home/u/Pictures/Ein%20Bild%20%281%29.jpg',
    );
    expect(PhotoThumbnails.uriOf('/p/é.jpg'), 'file:///p/%C3%A9.jpg');
  });

  testWidgets('tEXt chunks go in and come out', (tester) async {
    final png = await tester.runAsync(() => _png(4, 4));
    final tagged = withPngText(png!, {'Thumb::MTime': '42', 'Software': 'x'});
    expect(pngText(tagged), {'Thumb::MTime': '42', 'Software': 'x'});
    final image = await tester.runAsync(() => _decode(tagged));
    expect(image!.width, 4, reason: 'the chunks keep the PNG valid');
  });

  group('with a cache folder', () {
    late Directory dir;
    late String photo;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('thumbs');
      photo = p.join(dir.path, 'Pictures', 'photo.png');
      Directory(p.dirname(photo)).createSync();
    });
    tearDown(() => dir.deleteSync(recursive: true));

    testWidgets('a missing thumbnail is made at most 256 on a side, kept '
        '0600 with its URI and mtime, and used as it is the next time', (
      tester,
    ) async {
      await tester.runAsync(() async {
        File(photo).writeAsBytesSync(await _png(1024, 512));
      });
      final thumbs = PhotoThumbnails(cacheHome: p.join(dir.path, 'cache'));
      final made = await tester.runAsync(() => thumbs.of(photo));
      expect(made, isA<MemoryImage>());
      final image = await tester.runAsync(
        () async => _decode(await _bytesOf(made!)),
      );
      expect((image!.width, image.height), (256, 128));
      final cached = PhotoThumbnails.cachePathOf(
        p.join(dir.path, 'cache'),
        PhotoThumbnails.uriOf(photo),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      expect(File(cached).existsSync(), isTrue);
      expect(File(cached).statSync().modeString(), 'rw-------');
      final text = pngText(File(cached).readAsBytesSync());
      expect(text['Thumb::URI'], PhotoThumbnails.uriOf(photo));
      expect(
        text['Thumb::MTime'],
        '${File(photo).statSync().modified.millisecondsSinceEpoch ~/ 1000}',
      );
      final again = await tester.runAsync(() => thumbs.of(photo));
      expect(again, isA<FileImage>());
    });

    testWidgets('a thumbnail older than the photo is made again', (
      tester,
    ) async {
      await tester.runAsync(() async {
        File(photo).writeAsBytesSync(await _png(64, 64));
      });
      final cache = p.join(dir.path, 'cache');
      final cached = PhotoThumbnails.cachePathOf(
        cache,
        PhotoThumbnails.uriOf(photo),
      );
      Directory(p.dirname(cached)).createSync(recursive: true);
      final stale = await tester.runAsync(() => _png(8, 8));
      File(cached).writeAsBytesSync(
        withPngText(stale!, {
          'Thumb::URI': PhotoThumbnails.uriOf(photo),
          'Thumb::MTime': '1',
        }),
      );
      final thumbs = PhotoThumbnails(cacheHome: cache);
      expect(await tester.runAsync(() => thumbs.of(photo)), isA<MemoryImage>());
    });

    testWidgets('a photo that is gone has no thumbnail', (tester) async {
      final thumbs = PhotoThumbnails(cacheHome: p.join(dir.path, 'cache'));
      expect(await tester.runAsync(() => thumbs.of(photo)), isNull);
    });
  });

  testWidgets('a JPEG turned by its EXIF orientation decodes upright', (
    tester,
  ) async {
    // 40 × 20 pixels stored, orientation 6 (turned a quarter clockwise).
    final bytes = File('test/photo_search/fixtures/rotated.jpg')
        .readAsBytesSync();
    final image = await tester.runAsync(() => _decode(bytes));
    expect((image!.width, image.height), (20, 40));
  });
}
