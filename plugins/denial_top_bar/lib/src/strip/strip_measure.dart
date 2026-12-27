import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_sdk/system.dart';
import 'package:flutter/widgets.dart';

import 'strip_look.dart';
import 'strip_plan.dart';

/// What the bar shows now, as words.
class StripShows {
  const StripShows({
    required this.strings,
    required this.tray,
    required this.workspaces,
    required this.workspacesTogether,
    required this.media,
    required this.marks,
    required this.battery,
    required this.load,
    required this.date,
    required this.time,
  });

  final ShellStrings strings;
  final int tray;

  /// Null while workspaces are off.
  final WorkspaceStatus? workspaces;

  /// "1 of 4", for all of them.
  final String workspacesTogether;
  final ({String title, bool playing})? media;
  final List<StatusMarkState> marks;

  /// Null on a computer with none.
  final BatteryStatus? battery;
  final List<({String name, ({String load, String? heat}) words})> load;
  final String date;
  final String time;

  String get batteryValue =>
      '${strings.numberValue(battery!.capacity ?? 0)}${strings.percentSign}';

  /// The time for a bar down a side: hours over minutes.
  List<String> get timeLines => time.split(RegExp(r'[:\s\u202f]+'));
}

/// Measures the strip's words in the face it draws them in.
class StripMeasure {
  final Map<String, double> _widths = {};
  TextStyle? _style;
  TextScaler _scaler = TextScaler.noScaling;
  double _line = 0;
  double _twoDigits = 0;

  /// After a change of face that keeps the style.
  void forget() {
    _widths.clear();
    _style = null;
  }

  double _width(String text) => _widths[text] ??= _lay(text).width;

  Size _lay(String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: _style),
      textDirection: TextDirection.ltr,
      textScaler: _scaler,
      maxLines: 1,
    )..layout();
    // Up to a whole pixel: a slot a hair short of its words cuts them.
    final size = Size(painter.width.ceilToDouble(), painter.height);
    painter.dispose();
    return size;
  }

  /// The room a load is drawn in: two figures at least, so that one going
  /// from 9 % to 10 % moves nothing.
  double loadWidth(String load) => math.max(_width(load), _twoDigits);

  /// How long each part is: across the bar its words with a gap between them,
  /// down a side its lines; half a unit before and after.
  StripContent of(
    BuildContext context,
    StripLook look,
    bool horizontal,
    StripShows shows,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_style != look.text || _scaler != scaler) {
      _widths.clear();
      _style = look.text;
      _scaler = scaler;
      _line = _lay('0').height;
    }
    // The same track titles come round; an evening of them does not.
    if (_widths.length > 256) _widths.clear();
    final percent = shows.strings.percentSign;
    _twoDigits = _width('00$percent');

    final pad = 2 * look.space.s;
    double across(Iterable<double> widths, {bool glyph = false}) {
      final parts = [if (glyph) look.glyph, ...widths];
      return pad +
          parts.fold<double>(0, (sum, width) => sum + width) +
          look.gap * math.max(0, parts.length - 1);
    }

    double down(int lines, {bool glyph = false}) =>
        pad + (glyph ? look.glyph : 0) + lines * _line;

    double item(List<String> words, {bool glyph = false}) => horizontal
        ? across(words.map(_width), glyph: glyph)
        : down(words.length, glyph: glyph);

    final title = shows.media?.title ?? '';
    return StripContent(
      padding: look.space.s,
      square: look.square,
      tray: shows.tray,
      workspaces: shows.workspaces?.count ?? 0,
      workspacesTogether: item([shows.workspacesTogether]),
      media: shows.media != null,
      mediaTitle: horizontal && title.isNotEmpty
          ? across([math.min(_width(title), look.space.xl * 8)], glyph: true)
          : null,
      marks: shows.marks.length,
      battery: shows.battery == null
          ? null
          : item([shows.batteryValue], glyph: true),
      load: [
        for (final (:name, :words) in shows.load)
          if (horizontal)
            StripLength(
              across([
                _width(name),
                loadWidth(words.load),
                if (words.heat case final heat?) _width(heat),
              ]),
              across([
                _width(name),
                math.max(loadWidth(words.load), _width('100$percent')),
                if (words.heat case final heat?) _width(heat),
              ]),
            )
          else
            StripLength(down(words.heat == null ? 2 : 3)),
      ],
      clock: horizontal
          ? across([_width(shows.time)])
          : down(shows.timeLines.length),
      clockWithDate: horizontal
          ? across([_width('${shows.date} ${shows.time}')])
          : null,
    );
  }
}
