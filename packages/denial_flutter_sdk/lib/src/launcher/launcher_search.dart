import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../launcher.dart';

/// Finds applications by what a person types. Every launcher ranks with
/// [matchLauncherSearch], so the desk launcher and the phone's drawer find the
/// same apps in the same order, and Enter opens the same first one.
///
/// Build it once per catalog and keep it while the catalog is the same
/// list; [match] then costs one pass over the applications.
class LauncherSearchIndex {
  LauncherSearchIndex(this.applications)
    : _entries = [
        for (final app in applications)
          (
            app: app,
            entry: LauncherSearchEntry(
              name: app.name,
              searchableText: app.searchableText,
              description: app.description,
            ),
          ),
      ];

  /// The catalog, in the order a match keeps within a rank.
  final List<LauncherApplication> applications;
  final List<({LauncherApplication app, LauncherSearchEntry entry})> _entries;

  /// The applications that [query] finds, best first. A blank query finds
  /// every one, in catalog order.
  List<LauncherApplication> match(String query) => query.trim().isEmpty
      ? applications
      : List.unmodifiable([
          for (final found in matchLauncherSearch(
            _entries,
            (item) => item.entry,
            query,
          ))
            found.app,
        ]);
}

/// The [applications] that [query] finds, best first; [entryOf] gives what a
/// search reads of each. A blank query finds them all.
///
/// A query finds an application when each of its words appears in what the
/// search reads of it. The best matches come first:
///
/// 1. the name starts with the query ("fi" finds Files);
/// 2. each word starts a word of the name ("te ed" finds Text Editor,
///    "office" finds LibreOffice Writer);
/// 3. the name holds the query;
/// 4. the searchable text (ID, name, categories, keywords) holds each word;
/// 5. it does with the description, the generic name and the comment
///    ("browser" finds Firefox by its generic name).
///
/// Within a rank, applications keep their order. Case and runs of space do
/// not matter.
List<T> matchLauncherSearch<T>(
  Iterable<T> applications,
  LauncherSearchEntry Function(T application) entryOf,
  String query,
) {
  final normalized = _normalize(query);
  if (normalized.isEmpty) return List.of(applications);
  final terms = normalized.split(' ');
  final ranks = List.generate(_rankCount, (_) => <T>[]);
  for (final application in applications) {
    final rank = entryOf(application)._rank(normalized, terms);
    if (rank != null) ranks[rank].add(application);
  }
  return [for (final rank in ranks) ...rank];
}

const _rankCount = 5;

final _spaces = RegExp(r'\s+');

/// Splits a name into words: at anything that is not a letter or digit, and
/// where a lower-case letter meets an upper-case one ("LibreOffice").
final _wordBreaks = RegExp(
  r'[^\p{L}\p{N}]+|(?<=\p{Ll})(?=\p{Lu})',
  unicode: true,
);

String _normalize(String text) =>
    text.trim().toLowerCase().replaceAll(_spaces, ' ');

/// What a search reads of one application, prepared once per catalog.
@immutable
class LauncherSearchEntry {
  LauncherSearchEntry({
    required String name,
    required String searchableText,
    String description = '',
  }) : _name = _normalize(name),
       _words = [
         for (final word in name.split(_wordBreaks))
           if (word.isNotEmpty) word.toLowerCase(),
       ],
       _text = _normalize(searchableText),
       _description = _normalize(description);

  final String _name;
  final List<String> _words;
  final String _text;
  final String _description;

  /// 0 is the best match; null is none.
  int? _rank(String query, List<String> terms) {
    if (_name.startsWith(query)) return 0;
    if (terms.every(_startsAWord)) return 1;
    if (_name.contains(query)) return 2;
    if (terms.every(_text.contains)) return 3;
    if (terms.every(
      (term) => _text.contains(term) || _description.contains(term),
    )) {
      return 4;
    }
    return null;
  }

  bool _startsAWord(String term) => _words.any((word) => word.startsWith(term));
}

/// One thing a [ShellLauncherSource] found, with a key unique across all
/// sources.
typedef LauncherSourceHit = ({String key, LauncherResult result});

/// Asks every [ShellLauncherSource] at once and keeps only the latest
/// search's answer.
class LauncherSourceSearch {
  int _generation = 0;

  /// What [sources] find for [query]. Completes with `null` when a later
  /// [search] or [cancel] came first; with nothing for a blank query.
  /// A source that fails or throws adds nothing and hides nothing.
  Future<List<LauncherSourceHit>?> search(
    Iterable<ShellLauncherSource> sources,
    String query,
  ) async {
    final generation = ++_generation;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const [];
    }
    final found = await Future.wait([
      for (final source in sources)
        Future(() => source.search(trimmed))
            .then(
              (results) => <LauncherSourceHit>[
                for (final result in results)
                  (key: 'result:${source.id}:${result.id}', result: result),
              ],
            )
            // One failing source must not hide what the others found.
            .catchError((Object error) {
              debugPrint('Launcher source ${source.id} failed: $error');
              return const <LauncherSourceHit>[];
            }),
    ]);
    if (generation != _generation) return null;
    return [for (final hits in found) ...hits];
  }

  /// Drops the answer of the search in flight.
  void cancel() => _generation++;
}
