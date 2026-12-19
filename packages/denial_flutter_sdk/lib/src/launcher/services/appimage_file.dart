import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../models/desktop_app_details.dart';
import '../runtime_paths.dart';

/// The AppImage a desktop entry's command runs, when the user may remove
/// it: [argv] (the entry's `Exec`, split) names an AppImage directly or
/// through `appimage-run`, the AppImage is a file of its own in the user's
/// home that the user may move, and the entry is the user's own. Null for
/// every other app.
Future<AppImageInstaller?> appImageInstallerOf({
  required List<String> argv,
  required String desktopPath,
  required String? icon,
  String? homepage,
  required RuntimePaths paths,
}) async {
  if (argv.isEmpty) return null;
  final String path;
  if (p.basename(argv.first) == 'appimage-run') {
    if (argv.length < 2) return null;
    path = argv[1];
  } else {
    path = argv.first;
    if (!path.toLowerCase().endsWith('.appimage')) return null;
  }
  if (!p.isAbsolute(path) ||
      p.normalize(path) != path ||
      !p.isWithin(paths.homeDir, path) ||
      !p.isWithin(p.join(paths.dataHome, 'applications'), desktopPath)) {
    return null;
  }
  // A link would go to the trash without the AppImage it points at.
  if (await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.file) {
    return null;
  }
  if (!await _ownerMayWrite(path) || !await _ownerMayWrite(p.dirname(path))) {
    return null;
  }
  RandomAccessFile? file;
  try {
    file = await File(path).open();
    if (!await _isAppImage(file)) return null;
    return AppImageInstaller(
      path,
      desktopPath: desktopPath,
      icon: icon,
      homepage: homepage,
      updateInformation: await _updateInformation(file),
    );
  } on FileSystemException {
    return null;
  } finally {
    await file?.close();
  }
}

/// Files in the home belong to its user, so the owner's write bit says
/// whether Denial, running as that user, may move them.
Future<bool> _ownerMayWrite(String path) async {
  final stat = await FileStat.stat(path);
  return stat.type != FileSystemEntityType.notFound && stat.mode & 0x80 != 0;
}

/// Type 1 and type 2 AppImages are ELF files with `AI` and their type at
/// byte 8 of the ELF identification.
Future<bool> _isAppImage(RandomAccessFile file) async {
  final head = await _readAt(file, 0, 11);
  return head.length == 11 &&
      head[0] == 0x7f &&
      head[1] == 0x45 &&
      head[2] == 0x4c &&
      head[3] == 0x46 &&
      head[8] == 0x41 &&
      head[9] == 0x49 &&
      (head[10] == 1 || head[10] == 2);
}

/// The AppImage runtime keeps its update information in the ELF section
/// `.upd_info`, so reading it takes the ELF header, the section headers and
/// their names: a few kilobytes, where the AppStream data inside the image
/// would need its squashfs read and decompressed.
Future<String?> _updateInformation(RandomAccessFile file) async {
  final header = await _readAt(file, 0, 64);
  if (header.length < 52) return null;
  final wide = header[4] == 2;
  if (!wide && header[4] != 1) return null;
  final endian = header[5] == 2 ? Endian.big : Endian.little;
  final view = ByteData.sublistView(header);
  int word(ByteData data, int at) =>
      wide ? data.getUint64(at, endian) : data.getUint32(at, endian);
  if (wide && header.length < 64) return null;
  final tableAt = word(view, wide ? 0x28 : 0x20);
  final entrySize = view.getUint16(wide ? 0x3a : 0x2e, endian);
  final count = view.getUint16(wide ? 0x3c : 0x30, endian);
  final namesIndex = view.getUint16(wide ? 0x3e : 0x32, endian);
  if (count == 0 ||
      count > _maxSections ||
      namesIndex >= count ||
      entrySize < (wide ? 0x28 : 0x18)) {
    return null;
  }
  final table = ByteData.sublistView(
    await _readAt(file, tableAt, entrySize * count),
  );
  if (table.lengthInBytes < entrySize * count) return null;
  ({int name, int offset, int size}) section(int index) {
    final at = index * entrySize;
    return (
      name: table.getUint32(at, endian),
      offset: word(table, at + (wide ? 0x18 : 0x10)),
      size: word(table, at + (wide ? 0x20 : 0x14)),
    );
  }

  final names = section(namesIndex);
  if (names.size > _maxNames) return null;
  final nameBytes = await _readAt(file, names.offset, names.size);
  for (var index = 0; index < count; index += 1) {
    final candidate = section(index);
    if (_nameAt(nameBytes, candidate.name) != '.upd_info') continue;
    final data = await _readAt(
      file,
      candidate.offset,
      candidate.size.clamp(0, _maxUpdateInformation),
    );
    final end = data.indexOf(0);
    final text = utf8
        .decode(end < 0 ? data : data.sublist(0, end), allowMalformed: true)
        .trim();
    return text.isEmpty ? null : text;
  }
  return null;
}

/// Bounds against a damaged or hostile header.
const int _maxSections = 1024;
const int _maxNames = 1 << 16;
const int _maxUpdateInformation = 4096;

String? _nameAt(Uint8List names, int at) {
  if (at >= names.length) return null;
  final end = names.indexOf(0, at);
  return ascii.decode(
    names.sublist(at, end < 0 ? names.length : end),
    allowInvalid: true,
  );
}

Future<Uint8List> _readAt(RandomAccessFile file, int at, int length) async {
  await file.setPosition(at);
  return file.read(length);
}
