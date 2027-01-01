import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

/// What `denial-redact check --json` found in a capture: the words the card
/// shows and the boxes it draws. The contract is nutus `apps/redact`
/// (`denial-redact-contract.md`); only `status: "found"` grows the card.
class PrivateDetailsCheck {
  const PrivateDetailsCheck({
    required this.count,
    required this.title,
    required this.kindsText,
    required this.imageWidth,
    required this.imageHeight,
    required this.boxes,
    required this.json,
    this.previewPath,
  });

  /// How many details: "Hide 3".
  final int count;

  /// "3 private details" and "Email, phone number and card number", as the
  /// tool words them for the card.
  final String title;
  final String kindsText;

  /// The image the boxes are in, in pixels.
  final double imageWidth;
  final double imageHeight;

  /// Every box of every find, in image pixels, padded as Markup hides.
  final List<Rect> boxes;

  /// The whole object as the tool printed it: Hide hands it back on stdin,
  /// so the file is not read twice.
  final String json;

  /// The image with every box pixelated, the same pixels Hide writes; null
  /// when the tool wrote none.
  final String? previewPath;

  /// [boxes] as shares of the image, for drawing over any size of it.
  List<Rect> get unitBoxes => [
    for (final box in boxes)
      Rect.fromLTWH(
        box.left / imageWidth,
        box.top / imageHeight,
        box.width / imageWidth,
        box.height / imageHeight,
      ),
  ];

  /// Reads the tool's output; null for every status but `found`, and for
  /// anything it cannot read (the card stays as it is).
  static PrivateDetailsCheck? parse(String stdout) {
    final Object? decoded;
    try {
      decoded = jsonDecode(stdout.trim());
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    if (decoded['v'] != 1 || decoded['status'] != 'found') return null;
    final width = _number(decoded['width']);
    final height = _number(decoded['height']);
    final count = decoded['count'];
    final title = decoded['title'];
    final kinds = decoded['kinds_text'];
    final finds = decoded['finds'];
    if (width == null ||
        height == null ||
        width <= 0 ||
        height <= 0 ||
        count is! int ||
        count < 1 ||
        title is! String ||
        kinds is! String ||
        finds is! List<Object?>) {
      return null;
    }
    final boxes = <Rect>[];
    for (final find in finds) {
      if (find is! Map<String, Object?>) return null;
      final list = find['boxes'];
      if (list is! List<Object?>) return null;
      for (final box in list) {
        final rect = _box(box);
        if (rect == null) return null;
        boxes.add(rect);
      }
    }
    if (boxes.isEmpty) return null;
    final preview = decoded['preview'];
    return PrivateDetailsCheck(
      count: count,
      title: title,
      kindsText: kinds,
      imageWidth: width,
      imageHeight: height,
      boxes: List.unmodifiable(boxes),
      json: stdout.trim(),
      previewPath: preview is String && preview.startsWith('/')
          ? preview
          : null,
    );
  }

  static Rect? _box(Object? value) {
    if (value is! Map<String, Object?>) return null;
    final x = _number(value['x']);
    final y = _number(value['y']);
    final w = _number(value['w']);
    final h = _number(value['h']);
    if (x == null || y == null || w == null || h == null || w <= 0 || h <= 0) {
      return null;
    }
    return Rect.fromLTWH(x, y, w, h);
  }

  static double? _number(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;
}

/// The finds on a capture, and whether Hide has run on it.
class PrivateDetails {
  const PrivateDetails(
    this.check, {
    required this.preview,
    this.hidden = false,
  });

  final PrivateDetailsCheck check;

  /// The preview's bytes ([PrivateDetailsCheck.previewPath]), or null: the
  /// card then draws each box over the capture itself.
  final Uint8List? preview;

  /// Hide ran: the file and the clipboard hold the hidden image, and the
  /// card offers Undo.
  final bool hidden;

  PrivateDetails withHidden(bool hidden) =>
      PrivateDetails(check, preview: preview, hidden: hidden);
}

/// Settings › Privacy › "Private details in images" › After a screenshot:
/// `privacy.details.screenshot` in Denial's settings document, the file the
/// tool reads too. On unless the key says false; a missing or broken file
/// keeps the default.
abstract final class PrivateDetailsSwitch {
  static const bool byDefault = true;

  /// `$XDG_CONFIG_HOME/denial/settings.json`, else under `$HOME/.config`.
  static String? settingsPath(Map<String, String> environment) {
    final config = environment['XDG_CONFIG_HOME'];
    if (config != null && config.startsWith('/')) {
      return '$config/denial/settings.json';
    }
    final home = environment['HOME'];
    if (home == null || !home.startsWith('/')) return null;
    return '$home/.config/denial/settings.json';
  }

  /// The switch as the document [contents] sets it.
  static bool fromDocument(String contents) {
    try {
      final document = jsonDecode(contents);
      if (document case {
        'privacy': {'details': {'screenshot': final bool on}},
      }) {
        return on;
      }
    } on FormatException {
      // A broken file keeps the default, as the tool does.
    }
    return byDefault;
  }

  /// Reads the switch now: the card asks at each screenshot.
  static Future<bool> read(Map<String, String> environment) async {
    final path = settingsPath(environment);
    if (path == null) return byDefault;
    try {
      return fromDocument(await File(path).readAsString());
    } on FileSystemException {
      return byDefault;
    }
  }
}
