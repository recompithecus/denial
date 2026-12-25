import 'package:flutter/widgets.dart';

import '../icons/shell_engine_fonts.dart' show isEngineFont;
import 'shell_density.dart';
import 'tokens.dart';

/// [value] as a log line quotes it: one line, at most 80 characters.
String themeQuote(Object? value) {
  final line = '$value'.replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ');
  return line.length <= 80 ? line : '${line.substring(0, 79)}…';
}

/// The fields of one JSON object in a theme file.
///
/// A token class lists its fields once, as calls on this interface
/// (shell_theme_codec.dart). [ShellThemeReader] answers each call from the
/// file and [ShellThemeWriter] records it, so what a theme can be read from
/// and what it is written as are the same list.
abstract interface class ShellThemeFields {
  /// The value [key] names, as [kind] reads it. Left out, it is [current];
  /// a field that needs a value and has none refuses the section.
  T field<T>(String key, T? current, ShellThemeValue<T> kind);

  /// The object [key] names; its own fields left out keep [current]'s.
  T object<T extends Object>(
    String key,
    T current,
    T Function(ShellThemeFields fields, T current) read,
  );

  /// As [object], for one a theme may go without: null in the file is none.
  T? optionalObject<T extends Object>(
    String key,
    T? current,
    T Function(ShellThemeFields fields, T? current) read,
  );

  /// The value of a field the format no longer writes, or null: [key] has its
  /// new place, and an older file still says it here.
  T? retired<T extends Object>(String key, ShellThemeValue<T> kind);

  /// Whether the file has [key]; a theme being written gives everything.
  bool gives(String key);

  /// Refuses the section, saying [why], unless the fields just read are
  /// right together.
  void check(bool right, String why);
}

/// Reads fields from decoded JSON. Throws a [FormatException] that names the
/// field when a value is of the wrong type or out of range.
class ShellThemeReader implements ShellThemeFields {
  ShellThemeReader(
    this._json,
    this._path,
    this._unknown, [
    this._families = const {},
  ]);

  final Map<String, Object?> _json;
  final String _path;
  final List<String> _unknown;

  /// The theme's own fonts, by the family names it knows them by.
  final Map<String, String> _families;
  final Set<String> _known = <String>{};

  /// Reads [json] at [path] with [read]; the names of fields nobody asked
  /// for join [unknown].
  static T readObject<T>(
    Object? json,
    String path,
    List<String> unknown,
    T Function(ShellThemeFields fields) read, {
    Map<String, String> families = const {},
  }) {
    if (json is! Map<String, Object?>) {
      throw FormatException(
        '$path: expected an object, found ${themeQuote(json)}',
      );
    }
    final reader = ShellThemeReader(json, path, unknown, families);
    final value = read(reader);
    unknown.addAll(
      json.keys
          .where((key) => !reader._known.contains(key))
          .map((key) => '$path.${themeQuote(key)}'),
    );
    return value;
  }

  @override
  T field<T>(String key, T? current, ShellThemeValue<T> kind) {
    _known.add(key);
    if (!_json.containsKey(key)) {
      if (current is T) return current;
      throw FormatException('$_path.$key: missing, and Denial has none');
    }
    final json = _json[key];
    if (kind.accepts(json)) {
      final value = kind.read(json);
      return _families.isEmpty ? value : _loaded(value, kind);
    }
    throw FormatException(
      '$_path.$key: expected ${kind.what}, found ${themeQuote(json)}',
    );
  }

  /// A font family as the engine has it, when the theme brings the font.
  T _loaded<T>(T value, ShellThemeValue<Object?> kind) {
    String own(String family) => _families[family] ?? family;
    final inner = kind is Optional ? kind.kind : kind;
    return switch (value) {
      final String family when inner is _Family => own(family) as T,
      final List<String> families when inner is _Families =>
        [for (final family in families) own(family)] as T,
      _ => value,
    };
  }

  @override
  T object<T extends Object>(
    String key,
    T current,
    T Function(ShellThemeFields fields, T current) read,
  ) {
    _known.add(key);
    if (!_json.containsKey(key)) return current;
    return readObject(
      _json[key],
      '$_path.$key',
      _unknown,
      (fields) => read(fields, current),
      families: _families,
    );
  }

  @override
  T? optionalObject<T extends Object>(
    String key,
    T? current,
    T Function(ShellThemeFields fields, T? current) read,
  ) {
    _known.add(key);
    if (!_json.containsKey(key)) return current;
    if (_json[key] == null) return null;
    return readObject(
      _json[key],
      '$_path.$key',
      _unknown,
      (fields) => read(fields, current),
      families: _families,
    );
  }

  @override
  T? retired<T extends Object>(String key, ShellThemeValue<T> kind) =>
      gives(key) ? field(key, null, kind) : null;

  @override
  bool gives(String key) => _json.containsKey(key);

  @override
  void check(bool right, String why) {
    if (!right) throw FormatException('$_path: $why');
  }
}

/// Records every field's current value as JSON.
class ShellThemeWriter implements ShellThemeFields {
  final Map<String, Object?> json = <String, Object?>{};

  @override
  T field<T>(String key, T? current, ShellThemeValue<T> kind) {
    final value = current as T;
    json[key] = kind.write(value);
    return value;
  }

  @override
  T object<T extends Object>(
    String key,
    T current,
    T Function(ShellThemeFields fields, T current) read,
  ) {
    final writer = ShellThemeWriter();
    read(writer, current);
    json[key] = writer.json;
    return current;
  }

  @override
  T? optionalObject<T extends Object>(
    String key,
    T? current,
    T Function(ShellThemeFields fields, T? current) read,
  ) {
    if (current == null) {
      json[key] = null;
      return null;
    }
    return object<T>(key, current, read);
  }

  @override
  T? retired<T extends Object>(String key, ShellThemeValue<T> kind) => null;

  @override
  bool gives(String key) => true;

  @override
  void check(bool right, String why) {}
}

/// One kind of value: how it looks in a file, both ways.
abstract class ShellThemeValue<T> {
  const ShellThemeValue(this.what);

  /// What a file must hold, for the message when it does not.
  final String what;

  bool accepts(Object? json);

  /// The value of [json], which [accepts] took.
  T read(Object? json);
  Object? write(T value);
}

/// The kinds of value a theme file holds.
abstract final class As {
  static const length = _Number('a length from 0 to 10000', 0, 10000);

  /// The width of a line round a surface, which grows inward over it.
  static const outline = _Number('a width from 0 to 8', 0, 8);

  /// The desktop's bar as a line: a part that is hit, the room round one, and
  /// a menu's least width. A bar of any other size would hold nothing.
  static const barItem = _Number('a length from 12 to 64', 12, 64);
  static const barGap = _Number('a length from 0 to 48', 0, 48);
  static const barMenu = _Number('a length from 160 to 800', 160, 800);
  static const textSize = _Number('a text size from 1 to 200', 1, 200);
  static const signed = _Number('a number from -100 to 100', -100, 100);
  static const share = _Number('a share from 0 to 1', 0, 1);
  static const ratio = _Number('a ratio from 0.01 to 10', 0.01, 10);

  /// Zero keeps the colour the user chose.
  static const contrast = _Number(
    'a contrast from 1 to 21, or 0',
    1,
    21,
    orZero: true,
  );
  static const stiffness = _Number(
    'a stiffness over 0, to 10000',
    0,
    10000,
    over: true,
  );
  static const damping = _Number(
    'a damping over 0, to 1000',
    0,
    1000,
    over: true,
  );

  /// A digit's share of its key. Stricter than other shares: outside it a
  /// digit is too small to read or leaves its key.
  static const digit = _Number('a share from 0.3 to 0.9', 0.3, 0.9);

  /// The widest a drawer's tile may be. Stricter than other lengths: a
  /// screen has no room for the columns of a narrower one.
  static const tileWidth = _Number('a width from 24 to 10000', 24, 10000);

  /// A greatest length; null is no limit.
  static const limit = _Limit();
  static const count = _Whole('a whole number from 1 to 1000', 1, 1000);
  static const flag = _Flag();
  static const duration = _Milliseconds();
  static const curve = _Bezier();
  static const weight = _Weight();
  static const color = _Color();

  /// For a place that cannot show an alpha, which would be lost.
  static const opaqueColor = _OpaqueColor();
  static const family = _Family();
  static const families = _Families();
  static const features = _Features();
  static const decoration = _NoDecoration();
}

/// A value of [kind], or null for none.
class Optional<T extends Object> extends ShellThemeValue<T?> {
  const Optional(this.kind) : super('a value or null');

  final ShellThemeValue<T> kind;

  @override
  String get what => '${kind.what}, or null';
  @override
  bool accepts(Object? json) => json == null || kind.accepts(json);
  @override
  T? read(Object? json) => json == null ? null : kind.read(json);
  @override
  Object? write(T? value) => value == null ? null : kind.write(value);
}

/// A value for a finger and one for a pointer, `{"touch": 5.5, "pointer":
/// 3}`, or one for both.
class ByInput<T extends Object> extends ShellThemeValue<ShellByInput<T>> {
  const ByInput(this.kind) : super('a value by input');

  final ShellThemeValue<T> kind;

  @override
  String get what => '${kind.what}, or one each for touch and pointer';
  @override
  bool accepts(Object? json) => switch (json) {
    {'touch': final touch, 'pointer': final pointer} when json.length == 2 =>
      kind.accepts(touch) && kind.accepts(pointer),
    _ => kind.accepts(json),
  };
  @override
  ShellByInput<T> read(Object? json) => switch (json) {
    {'touch': final touch, 'pointer': final pointer} => ShellByInput(
      touch: kind.read(touch),
      pointer: kind.read(pointer),
    ),
    _ => ShellByInput.both(kind.read(json)),
  };
  @override
  Object? write(ShellByInput<T> value) => value.touch == value.pointer
      ? kind.write(value.touch)
      : {
          'touch': kind.write(value.touch),
          'pointer': kind.write(value.pointer),
        };
}

/// One of an enum's names: `"strip"`, or `{"kind": "strip"}`.
class Choice<T extends Enum> extends ShellThemeValue<T> {
  const Choice(this.values) : super('a choice');

  final List<T> values;

  static Object? _name(Object? json) =>
      json is Map<String, Object?> ? json['kind'] : json;

  @override
  String get what => 'one of ${values.map((value) => value.name).join(', ')}';
  @override
  bool accepts(Object? json) =>
      values.any((value) => value.name == _name(json));
  @override
  T read(Object? json) =>
      values.firstWhere((value) => value.name == _name(json));
  @override
  Object? write(T value) => value.name;
}

/// [value] without the `.0` of a whole number.
num _short(double value) =>
    value == value.truncateToDouble() ? value.toInt() : value;

class _Number extends ShellThemeValue<double> {
  const _Number(
    super.what,
    this.least,
    this.most, {
    this.over = false,
    this.orZero = false,
  });

  final double least;
  final double most;

  /// Whether the value must be over [least], not at it.
  final bool over;

  /// Whether zero is taken too, under [least].
  final bool orZero;

  @override
  bool accepts(Object? json) =>
      json is num &&
      json.isFinite &&
      ((over ? json > least : json >= least) || orZero && json == 0) &&
      json <= most;
  @override
  double read(Object? json) => (json! as num).toDouble();
  @override
  Object? write(double value) => _short(value);
}

class _Limit extends ShellThemeValue<double> {
  const _Limit() : super('a length from 0 to 10000, or null for no limit');

  @override
  bool accepts(Object? json) => json == null || As.length.accepts(json);
  @override
  double read(Object? json) =>
      json == null ? double.infinity : As.length.read(json);
  @override
  Object? write(double value) => value.isInfinite ? null : _short(value);
}

/// A whole number from [least] to [most], written `90` or `90.0`.
bool _isWhole(Object? json, int least, int most) =>
    json is num && json >= least && json <= most && json == json.truncate();

class _Whole extends ShellThemeValue<int> {
  const _Whole(super.what, this.least, this.most);

  final int least;
  final int most;

  @override
  bool accepts(Object? json) => _isWhole(json, least, most);
  @override
  int read(Object? json) => (json! as num).toInt();
  @override
  Object? write(int value) => value;
}

class _Flag extends ShellThemeValue<bool> {
  const _Flag() : super('true or false');

  @override
  bool accepts(Object? json) => json is bool;
  @override
  bool read(Object? json) => json! as bool;
  @override
  Object? write(bool value) => value;
}

class _Milliseconds extends ShellThemeValue<Duration> {
  const _Milliseconds() : super('whole milliseconds from 0 to 60000');

  @override
  bool accepts(Object? json) => _isWhole(json, 0, 60000);
  @override
  Duration read(Object? json) => Duration(milliseconds: (json! as num).toInt());
  @override
  Object? write(Duration value) => value.inMilliseconds;
}

/// A cubic bezier from 0,0 to 1,1 by its two handles, as CSS writes one:
/// `[0.2, 0, 0, 1]`. Time only goes forward, so both x lie in 0..1; y may
/// overshoot a little.
class _Bezier extends ShellThemeValue<Cubic> {
  const _Bezier() : super('four numbers of a bezier, x from 0 to 1');

  static const _x = _Number('', 0, 1);
  static const _y = _Number('', -2, 3);

  @override
  bool accepts(Object? json) => switch (json) {
    [final x1, final y1, final x2, final y2] =>
      _x.accepts(x1) && _y.accepts(y1) && _x.accepts(x2) && _y.accepts(y2),
    _ => false,
  };
  @override
  Cubic read(Object? json) {
    final [x1, y1, x2, y2] = (json! as List).cast<num>();
    return Cubic(x1.toDouble(), y1.toDouble(), x2.toDouble(), y2.toDouble());
  }

  @override
  Object? write(Cubic value) => [
    for (final part in [value.a, value.b, value.c, value.d]) _short(part),
  ];
}

class _Weight extends ShellThemeValue<FontWeight> {
  const _Weight() : super('a font weight from 1 to 1000');

  @override
  bool accepts(Object? json) => _isWhole(json, 1, 1000);
  @override
  FontWeight read(Object? json) => FontWeight((json! as num).toInt());
  @override
  Object? write(FontWeight value) => value.value;
}

class _Color extends ShellThemeValue<Color> {
  const _Color() : super('a colour, "#RRGGBB" or "#AARRGGBB"');

  static final RegExp _hex = RegExp(r'^#(?:[0-9a-fA-F]{2})?[0-9a-fA-F]{6}$');

  @override
  bool accepts(Object? json) => json is String && _hex.hasMatch(json);
  @override
  Color read(Object? json) => Color(
    int.parse((json! as String).substring(1).padLeft(8, 'f'), radix: 16),
  );
  @override
  Object? write(Color value) {
    final hex = value.toARGB32().toRadixString(16).padLeft(8, '0');
    return '#${hex.startsWith('ff') ? hex.substring(2) : hex}';
  }
}

class _OpaqueColor extends _Color {
  const _OpaqueColor();

  @override
  String get what => 'an opaque colour, "#RRGGBB"';
  @override
  bool accepts(Object? json) => super.accepts(json) && read(json).a == 1;
}

class _Family extends ShellThemeValue<String> {
  const _Family() : super('a font family, not a name of the shell\'s own');

  @override
  bool accepts(Object? json) =>
      json is String &&
      json.length <= maximumShellFontFamilyLength &&
      !isEngineFont(json) &&
      !json.runes.any((rune) => rune < 0x20 || rune == 0x7f);
  @override
  String read(Object? json) => json! as String;
  @override
  Object? write(String value) => value;
}

class _Families extends ShellThemeValue<List<String>> {
  const _Families() : super('a list of font families');

  @override
  bool accepts(Object? json) => json is List && json.every(As.family.accepts);
  @override
  List<String> read(Object? json) => List.unmodifiable(json! as List);
  @override
  Object? write(List<String> value) => value;
}

/// OpenType features as in CSS's `font-feature-settings`, `=` between a tag
/// and a value other than 1: `["tnum", "ss01=2"]`.
class _Features extends ShellThemeValue<List<FontFeature>> {
  const _Features() : super('a list of font features such as "tnum"');

  static final RegExp _feature = RegExp(
    r'^([\x20-\x3c\x3e-\x7e]{4})(?:=(\d{1,5}))?$',
  );

  @override
  bool accepts(Object? json) =>
      json is List &&
      json.every((item) => item is String && _feature.hasMatch(item));
  @override
  List<FontFeature> read(Object? json) => [
    for (final item in (json! as List).cast<String>())
      if (_feature.firstMatch(item) case final match?)
        FontFeature(match[1]!, int.parse(match[2] ?? '1')),
  ];
  @override
  Object? write(List<FontFeature> value) => [
    for (final feature in value)
      feature.value == 1
          ? feature.feature
          : '${feature.feature}=${feature.value}',
  ];
}

/// The shell's text is never decorated: `"none"` says so where a style would
/// otherwise inherit one.
class _NoDecoration extends ShellThemeValue<TextDecoration> {
  const _NoDecoration() : super('"none"');

  @override
  bool accepts(Object? json) => json == 'none';
  @override
  TextDecoration read(Object? json) => TextDecoration.none;
  @override
  Object? write(TextDecoration value) => 'none';
}
