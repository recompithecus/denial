import 'dart:ui' show Rect;

import 'markup_editor.dart';

/// The screen recording editor's command line, as agreed with denial-apps:
/// `denial-clip [--share] [--fresh] [--scale S] [--from X,Y,W,H] [PATH]`.
/// It ends as the screenshot editor does ([parseMarkupResult]): on Done it
/// prints `saved <absolute path>`, then optionally `redacted`, and exits 0
/// on Done, Back or Discard.
abstract final class ClipEditor {
  static const String program = 'denial-clip';

  /// Where denial-apps installs it when it is not on PATH.
  static const String installed = '/usr/lib/denial-apps/denial-clip';

  static const CaptureEditor editor = CaptureEditor(
    program: program,
    installed: installed,
    resultName: 'clip',
  );
}

/// The editor's arguments for the recording [file]: Edit opens it where the
/// thumbnail is (`--fresh --from X,Y,W,H PATH`), Share at the Share sheet
/// (`--fresh --share PATH`). `--fresh` marks a recording the card was made
/// for, which the editor may overwrite.
List<String> clipArguments({
  required String file,
  required bool share,
  required bool fresh,
  required Rect from,
}) {
  final rect = [from.left, from.top, from.width, from.height];
  return [
    if (fresh) '--fresh',
    if (share)
      '--share'
    else if (rect.every((value) => value.isFinite)) ...[
      '--from',
      rect.map(captureArgumentNumber).join(','),
    ],
    file,
  ];
}
