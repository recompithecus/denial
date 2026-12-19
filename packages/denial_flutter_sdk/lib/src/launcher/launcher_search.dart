import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../launcher.dart';

/// Finds applications by what a person types. Every launcher uses this one
/// index, so the desk launcher and the phone's drawer find the same apps.
///
/// Build it once per catalog and keep it while the catalog is the same
/// list; [match] then costs one pass over the applications.
class LauncherSearchIndex {
  LauncherSearchIndex(this.applications);

  /// The catalog, in the order a match keeps.
  final List<LauncherApplication> applications;

  /// The applications that [query] finds. A blank query finds every one.
  List<LauncherApplication> match(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return applications;
    }
    return applications
        .where((app) => app.searchableText.contains(normalized))
        .toList(growable: false);
  }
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
