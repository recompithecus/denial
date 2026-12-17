part of 'shell_settings.dart';

/// The keys a split keyboard shows between its halves.
enum ShellOskClusterPreset {
  /// Arrows, Ctrl and Alt, Esc and Tab, Home and End, Delete, Page Up and
  /// Down, Super and the language key.
  dpad,

  /// Digits with the arrows beside them.
  numpad,

  /// Arrows with cut, copy, paste, undo, redo and select all.
  editing;

  /// The preset after this one, back to the first after the last.
  ShellOskClusterPreset get next => values[(index + 1) % values.length];
}

@immutable
class ShellOskSettings {
  const ShellOskSettings({
    this.autocorrect = true,
    this.keyPopup = true,
    this.predictionLanguages = const <String>['en'],
    this.activePredictionLanguage,
    this.resizeApps = false,
    this.clusterPreset = ShellOskClusterPreset.dpad,
  });

  final bool autocorrect;
  final bool keyPopup;

  /// deniald resizes the phone app the keyboard types into to the space
  /// above it, once per keyboard motion, instead of the keyboard covering it.
  final bool resizeApps;

  /// The keys between a split keyboard's halves.
  final ShellOskClusterPreset clusterPreset;
  final List<String> predictionLanguages;
  final String? activePredictionLanguage;

  bool get canCyclePredictionLanguage => predictionLanguages.length > 1;

  String? get resolvedActivePredictionLanguage {
    if (!canCyclePredictionLanguage) return null;
    final active = activePredictionLanguage;
    if (active != null && predictionLanguages.contains(active)) {
      return active;
    }
    return null;
  }

  /// Spacebar label while cycling prediction languages: `IT + EN` for all
  /// enabled languages, or `IT` / `EN` when narrowed to one.
  String? get predictionLanguageLabel {
    if (!canCyclePredictionLanguage) return null;
    final active = resolvedActivePredictionLanguage;
    if (active != null) return active.toUpperCase();
    return predictionLanguages.map((code) => code.toUpperCase()).join(' + ');
  }

  /// Cycles from all enabled languages through each single language and back.
  ShellOskSettings cyclePredictionLanguage() {
    if (!canCyclePredictionLanguage) {
      return copyWith(clearActivePredictionLanguage: true);
    }
    final current = resolvedActivePredictionLanguage;
    if (current == null) {
      return copyWith(activePredictionLanguage: predictionLanguages.first);
    }
    final index = predictionLanguages.indexOf(current);
    if (index >= 0 && index + 1 < predictionLanguages.length) {
      return copyWith(activePredictionLanguage: predictionLanguages[index + 1]);
    }
    return copyWith(clearActivePredictionLanguage: true);
  }

  ShellOskSettings copyWith({
    bool? autocorrect,
    bool? keyPopup,
    List<String>? predictionLanguages,
    String? activePredictionLanguage,
    bool clearActivePredictionLanguage = false,
    bool? resizeApps,
    ShellOskClusterPreset? clusterPreset,
  }) {
    return ShellOskSettings(
      autocorrect: autocorrect ?? this.autocorrect,
      keyPopup: keyPopup ?? this.keyPopup,
      predictionLanguages: predictionLanguages ?? this.predictionLanguages,
      activePredictionLanguage: clearActivePredictionLanguage
          ? null
          : activePredictionLanguage ?? this.activePredictionLanguage,
      resizeApps: resizeApps ?? this.resizeApps,
      clusterPreset: clusterPreset ?? this.clusterPreset,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'autocorrect': autocorrect,
    'keyPopup': keyPopup,
    'predictionLanguages': predictionLanguages,
    'activePredictionLanguage': activePredictionLanguage,
    'resizeApps': resizeApps,
    'clusterPreset': clusterPreset.name,
  };

  factory ShellOskSettings.fromJson(Object? value) {
    final json = _map(value);
    const defaults = ShellOskSettings();
    final rawLanguages = json['predictionLanguages'];
    final List<String> predictionLanguages;
    if (rawLanguages is List) {
      final parsed = <String>[];
      for (final entry in rawLanguages) {
        if (entry is! String) continue;
        final code = entry.trim().toLowerCase();
        if (code.isNotEmpty && !parsed.contains(code)) {
          parsed.add(code);
          if (parsed.length >= 8) break;
        }
      }
      predictionLanguages = List<String>.unmodifiable(parsed);
    } else {
      predictionLanguages = defaults.predictionLanguages;
    }
    final rawActive = json['activePredictionLanguage'];
    String? activePredictionLanguage;
    if (rawActive is String) {
      final code = rawActive.trim().toLowerCase();
      if (predictionLanguages.length > 1 &&
          predictionLanguages.contains(code)) {
        activePredictionLanguage = code;
      }
    }
    return ShellOskSettings(
      autocorrect: json['autocorrect'] is bool
          ? json['autocorrect'] as bool
          : defaults.autocorrect,
      keyPopup: json['keyPopup'] is bool
          ? json['keyPopup'] as bool
          : defaults.keyPopup,
      predictionLanguages: predictionLanguages,
      activePredictionLanguage: activePredictionLanguage,
      resizeApps: json['resizeApps'] is bool
          ? json['resizeApps'] as bool
          : defaults.resizeApps,
      clusterPreset: _enumValue(
        ShellOskClusterPreset.values,
        json['clusterPreset'],
        defaults.clusterPreset,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellOskSettings &&
        other.autocorrect == autocorrect &&
        other.keyPopup == keyPopup &&
        listEquals(other.predictionLanguages, predictionLanguages) &&
        other.activePredictionLanguage == activePredictionLanguage &&
        other.resizeApps == resizeApps &&
        other.clusterPreset == clusterPreset;
  }

  @override
  int get hashCode => Object.hash(
    autocorrect,
    keyPopup,
    Object.hashAll(predictionLanguages),
    activePredictionLanguage,
    resizeApps,
    clusterPreset,
  );
}
