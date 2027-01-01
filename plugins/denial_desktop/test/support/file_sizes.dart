import 'package:denial_flutter_sdk/themes.dart';

/// The number at each place in [json], but colours and flags.
Iterable<List<String>> fileNumbers(
  Object? json, [
  List<String> at = const [],
]) => switch (json) {
  final Map<String, Object?> map => [
    for (final MapEntry(:key, :value) in map.entries)
      ...fileNumbers(value, [...at, key]),
  ],
  // Null is a number, or a name, that Denial leaves unsaid.
  num() || null => [at],
  _ => const [],
};

Map<String, Object?> fileWith(List<String> at, num value) => {
  at.first: at.length == 1 ? value : fileWith(at.sublist(1), value),
};

/// The theme of a file that says only [value] at [at], or null when the
/// shell refuses it.
ShellDesignTokens? fileTokens(Map<String, Object?> section) {
  final unknown = <String>[];
  try {
    final tokens = ShellThemeFile.tokens(section, 'sizes', unknown);
    return unknown.isEmpty ? tokens : null;
  } on FormatException {
    return null;
  }
}

/// The least and the most of what a file may say at [at].
List<num> fileEnds(List<String> at) => [
  [0, 0.01, 0.3, 1, 24, 100].firstWhere(
    (value) => fileTokens(fileWith(at, value)) != null,
    orElse: () => -1,
  ),
  [10000, 1000, 900, 200, 100, 21, 10, 8, 1, 0.9].firstWhere(
    (value) => fileTokens(fileWith(at, value)) != null,
    orElse: () => -1,
  ),
].where((value) => value >= 0).toList();

void _put(Map<String, Object?> into, List<String> at, num value) {
  var map = into;
  for (final key in at.take(at.length - 1)) {
    map =
        map.putIfAbsent(key, () => <String, Object?>{})!
            as Map<String, Object?>;
  }
  map[at.last] = value;
}

/// Every number a file holds, but weights and times, which move nothing.
final filePlaces = [
  for (final at in fileNumbers(
    ShellThemeFile.sectionOf(ShellDesignTokens.denial, complete: true),
  ))
    if (!at.last.toLowerCase().contains('weight') && at.first != 'motion') at,
];

/// Files with every number at its least, or at its most: each part of the
/// file alone, and all of them together.
Map<String, Map<String, Object?>> fileSections({required bool least}) {
  final sections = <String, Map<String, Object?>>{
    'everything': {},
    for (final at in filePlaces) at.first: {},
  };
  for (final at in filePlaces) {
    final ends = fileEnds(at);
    if (ends.isEmpty) continue;
    final value = least ? ends.first : ends.last;
    _put(sections['everything']!, at, value);
    _put(sections[at.first]!, at, value);
  }
  return sections;
}
