import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;

/// Photos' thumbnails as the freedesktop thumbnail spec keeps them:
/// `$XDG_CACHE_HOME/thumbnails/large/<md5 of the file URI>.png`, at most
/// 256 on a side, with `Thumb::URI` and `Thumb::MTime`. One there for the
/// file's current mtime is used as it is; a missing or stale one is made
/// from the photo, for the next program too, only when a tile asks for it
/// (the visible ones). Decoding runs in the engine's image decoder and the
/// file work on dart:io's thread pool, never in a frame.
///
/// Prior art: nutus apps/polkit/src/dialog/file_chooser/thumbs.rs, whose
/// URI and cache path rules this follows byte for byte.
class PhotoThumbnails {
  PhotoThumbnails({String? cacheHome, this.concurrency = 2})
    : cacheHome = cacheHome ?? defaultCacheHome();

  /// The long side of a "large" thumbnail.
  static const int side = 256;

  /// Photos larger than this are not decoded for a thumbnail.
  static const int largest = 64 << 20;

  final String? cacheHome;

  /// Thumbnails made at once; the rest wait their turn.
  final int concurrency;

  final _made = <String, Future<ImageProvider?>>{};
  final _queue = Queue<void Function()>();
  int _running = 0;

  /// `$XDG_CACHE_HOME`, else `~/.cache`.
  static String? defaultCacheHome() {
    final cache = Platform.environment['XDG_CACHE_HOME'];
    if (cache != null && cache.startsWith('/')) return cache;
    final home = Platform.environment['HOME'];
    return home == null ? null : p.join(home, '.cache');
  }

  /// The `file://` URI of [path], its bytes outside the unreserved set and
  /// `/` percent-encoded.
  static String uriOf(String path) {
    final out = StringBuffer('file://');
    for (final byte in utf8.encode(path)) {
      final unreserved =
          (byte >= 0x41 && byte <= 0x5a) ||
          (byte >= 0x61 && byte <= 0x7a) ||
          (byte >= 0x30 && byte <= 0x39) ||
          byte == 0x2d || // -
          byte == 0x2e || // .
          byte == 0x5f || // _
          byte == 0x7e || // ~
          byte == 0x2f; // /
      out.write(
        unreserved
            ? String.fromCharCode(byte)
            : '%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}',
      );
    }
    return out.toString();
  }

  /// Where the spec keeps the large thumbnail of [uri].
  static String cachePathOf(String cacheHome, String uri) => p.join(
    cacheHome,
    'thumbnails',
    'large',
    '${md5.convert(utf8.encode(uri))}.png',
  );

  /// The thumbnail of [path], or null when the photo is gone or cannot be
  /// read. The same request in flight is shared.
  Future<ImageProvider?> of(String path) => _made.putIfAbsent(
    path,
    () => _of(path).whenComplete(() {
      // Kept only while the file is: a changed photo asks again.
      _made.remove(path);
    }),
  );

  Future<ImageProvider?> _of(String path) async {
    final FileStat stat;
    try {
      stat = await File(path).stat();
    } on Object {
      return null;
    }
    if (stat.type != FileSystemEntityType.file) return null;
    final mtime = stat.modified.millisecondsSinceEpoch ~/ 1000;
    final uri = uriOf(path);
    final home = cacheHome;
    final cached = home == null ? null : cachePathOf(home, uri);
    if (cached != null && await _fresh(cached, uri, mtime)) {
      return FileImage(File(cached));
    }
    if (stat.size > largest) return null;
    return _turn(() => _make(path, uri, mtime, cached));
  }

  Future<T> _turn<T>(Future<T> Function() work) {
    final done = Completer<T>();
    void run() {
      _running++;
      work().then(done.complete, onError: done.completeError).whenComplete(() {
        _running--;
        if (_queue.isNotEmpty) _queue.removeFirst()();
      });
    }

    if (_running < concurrency) {
      run();
    } else {
      _queue.add(run);
    }
    return done.future;
  }

  /// Whether the cached PNG was made from the file as it is now.
  static Future<bool> _fresh(String cached, String uri, int mtime) async {
    try {
      final text = pngText(await File(cached).readAsBytes());
      return text['Thumb::MTime'] == '$mtime' &&
          (text['Thumb::URI'] ?? uri) == uri;
    } on Object {
      return false;
    }
  }

  Future<ImageProvider?> _make(
    String path,
    String uri,
    int mtime,
    String? cached,
  ) async {
    final Uint8List png;
    try {
      final bytes = await File(path).readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final scale =
          side /
          (descriptor.width > descriptor.height
              ? descriptor.width
              : descriptor.height);
      final codec = await descriptor.instantiateCodec(
        targetWidth: scale < 1 ? (descriptor.width * scale).round() : null,
        targetHeight: scale < 1 ? (descriptor.height * scale).round() : null,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      if (data == null) return null;
      png = withPngText(data.buffer.asUint8List(), {
        'Thumb::URI': uri,
        'Thumb::MTime': '$mtime',
        'Software': 'Denial',
      });
    } on Object {
      return null;
    }
    if (cached != null) unawaited(_keep(cached, png));
    return MemoryImage(png);
  }

  /// Writes the thumbnail for the next program: 0700 folder, 0600 file,
  /// atomically.
  static Future<void> _keep(String cached, Uint8List png) async {
    try {
      final folder = Directory(p.dirname(cached));
      if (!await folder.exists()) {
        await folder.create(recursive: true);
        _chmod(folder.path, 0x1c0); // 0700
      }
      final temporary = File('$cached.$pid.tmp');
      await temporary.writeAsBytes(const [], flush: true);
      _chmod(temporary.path, 0x180); // 0600, before the picture is in it
      await temporary.writeAsBytes(png, flush: true);
      await temporary.rename(cached);
    } on Object {
      // A read-only cache: the thumbnail is kept in memory only.
    }
  }
}

typedef _ChmodC = Int32 Function(Pointer<Utf8>, Uint32);
typedef _ChmodDart = int Function(Pointer<Utf8>, int);
final _ChmodDart _libcChmod = DynamicLibrary.process()
    .lookupFunction<_ChmodC, _ChmodDart>('chmod');

void _chmod(String path, int mode) {
  final native = path.toNativeUtf8();
  try {
    _libcChmod(native, mode);
  } finally {
    malloc.free(native);
  }
}

/// The tEXt key/value pairs of a PNG, read from chunk headers only.
Map<String, String> pngText(Uint8List png) {
  final text = <String, String>{};
  final data = ByteData.sublistView(png);
  var at = 8;
  while (at + 8 <= png.length) {
    final length = data.getUint32(at);
    final type = ascii.decode(png.sublist(at + 4, at + 8), allowInvalid: true);
    final start = at + 8;
    if (start + length > png.length) break;
    if (type == 'tEXt') {
      final chunk = png.sublist(start, start + length);
      final nul = chunk.indexOf(0);
      if (nul > 0) {
        text[latin1.decode(chunk.sublist(0, nul))] = latin1.decode(
          chunk.sublist(nul + 1),
        );
      }
    }
    if (type == 'IEND') break;
    at = start + length + 4;
  }
  return text;
}

/// [png] with tEXt chunks for [text] right after its header chunk.
Uint8List withPngText(Uint8List png, Map<String, String> text) {
  final header = ByteData.sublistView(png).getUint32(8);
  final split = 8 + 8 + header + 4;
  final out = BytesBuilder(copy: false)..add(png.sublist(0, split));
  for (final MapEntry(:key, :value) in text.entries) {
    final body = Uint8List.fromList([
      ...latin1.encode(key),
      0,
      ...latin1.encode(value),
    ]);
    final type = ascii.encode('tEXt');
    final length = ByteData(4)..setUint32(0, body.length);
    final crc = ByteData(4)..setUint32(0, _crc32([...type, ...body]));
    out
      ..add(length.buffer.asUint8List())
      ..add(type)
      ..add(body)
      ..add(crc.buffer.asUint8List());
  }
  out.add(png.sublist(split));
  return out.toBytes();
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xffffffff;
  for (final byte in bytes) {
    c = _crcTable[(c ^ byte) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) & 0xffffffff;
}
