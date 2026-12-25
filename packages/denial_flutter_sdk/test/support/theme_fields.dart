import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_codec.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_fields.dart';
import 'package:flutter/physics.dart';

/// Notes the Dart value of every field by its path, with no JSON between, so
/// that two token sets can be compared field by field: most token classes
/// compare by identity.
class RecordingFields implements ShellThemeFields {
  RecordingFields() : this._('', <String, Object?>{}, <String, Object>{});
  RecordingFields._(this._prefix, this.values, this.objects);

  final String _prefix;

  /// Every field's value. An object Flutter compares by value (a TextStyle,
  /// an EdgeInsets) is here whole, beside its parts.
  final Map<String, Object?> values;

  /// Every object, by its path.
  final Map<String, Object> objects;

  /// The names of the fields directly in the object at [path].
  Set<String> fieldsOf(String path) => {
    for (final key in values.keys.followedBy(objects.keys))
      if (path.isEmpty || key.startsWith('$path.'))
        key.substring(path.isEmpty ? 0 : path.length + 1).split('.').first,
  };

  @override
  T field<T>(String key, T? current, ShellThemeValue<T> kind) {
    values['$_prefix$key'] = current;
    return current as T;
  }

  @override
  T object<T extends Object>(
    String key,
    T current,
    T Function(ShellThemeFields fields, T current) read,
  ) {
    objects['$_prefix$key'] = current;
    if (!'${current.runtimeType}'.startsWith('Shell') &&
        current is! SpringDescription) {
      values['$_prefix$key'] = current;
    }
    read(RecordingFields._('$_prefix$key.', values, objects), current);
    return current;
  }

  @override
  T? optionalObject<T extends Object>(
    String key,
    T? current,
    T Function(ShellThemeFields fields, T? current) read,
  ) {
    if (current == null) {
      values['$_prefix$key'] = null;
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

/// Every field of [tokens] but its id, by path.
Map<String, Object?> fieldsOf(ShellDesignTokens tokens) {
  final recorder = RecordingFields();
  shellDesignTokens(recorder, tokens, id: tokens.id, surfaces: tokens.surfaces);
  return {...recorder.values, 'surfaces': tokens.surfaces};
}
