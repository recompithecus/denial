import 'package:flutter/foundation.dart';

/// How the photo index service found a photo
/// (org.denialwm.PhotoSearch1, hit field 3).
enum PhotoHitKind {
  /// What the photo shows matched the words (the description model).
  description,

  /// A word in the photo matched (text recognition); [PhotoHit.word] names it.
  text,

  /// Like the photo a Similar request started from.
  similar,

  /// No photo clearly fits: the nearest ones there are. A result set is
  /// either clear hits or only these, never a mix.
  closest;

  static PhotoHitKind? parse(String value) => switch (value) {
    'description' => description,
    'text' => text,
    'similar' => similar,
    'closest' => closest,
    _ => null,
  };
}

/// One photo the service found.
@immutable
class PhotoHit {
  const PhotoHit({
    required this.path,
    required this.score,
    required this.kind,
    this.word = '',
  });

  /// Absolute path of the photo.
  final String path;

  /// Best first; not a probability.
  final double score;
  final PhotoHitKind kind;

  /// The word as it appears in the photo, for [PhotoHitKind.text]; empty
  /// otherwise.
  final String word;

  @override
  bool operator ==(Object other) =>
      other is PhotoHit &&
      other.path == path &&
      other.score == score &&
      other.kind == kind &&
      other.word == word;

  @override
  int get hashCode => Object.hash(path, score, kind, word);
}

/// How a Search or Similar request ended.
enum PhotoSearchStatus {
  ok,

  /// The request was empty or too long.
  invalid,

  /// The NPU was occupied or timed out: only text hits, if any.
  busy,

  /// The models or their route are missing: only text hits, if any.
  unavailable,

  /// A newer request from this caller replaced it, or it was cancelled.
  cancelled,

  /// Similar: the photo it started from is gone or changed.
  notFound;

  static PhotoSearchStatus parse(String value) => switch (value) {
    'ok' => ok,
    'invalid' => invalid,
    'busy' => busy,
    'cancelled' => cancelled,
    'not-found' => notFound,
    // Anything the shell does not know is treated as the service missing.
    _ => unavailable,
  };

  /// Only text hits can be in the answer: the models did not run.
  bool get textOnly => this == busy || this == unavailable;
}

/// A Search or Similar answer.
@immutable
class PhotoAnswer {
  const PhotoAnswer(this.status, this.hits);

  static const PhotoAnswer cancelled = PhotoAnswer(
    PhotoSearchStatus.cancelled,
    [],
  );

  final PhotoSearchStatus status;
  final List<PhotoHit> hits;

  /// The service found no clear match and offers the nearest photos.
  bool get closest =>
      hits.isNotEmpty && hits.every((hit) => hit.kind == PhotoHitKind.closest);
}

/// The index as State() reports it.
@immutable
class PhotoIndexState {
  const PhotoIndexState({
    required this.done,
    required this.total,
    required this.textPending,
    required this.charging,
  });

  static const PhotoIndexState empty = PhotoIndexState(
    done: 0,
    total: 0,
    textPending: 0,
    charging: false,
  );

  /// Photos indexed.
  final int done;

  /// Photos known.
  final int total;

  /// Photos whose text is not read yet; reading waits for external power.
  final int textPending;
  final bool charging;

  bool get indexing => done < total;

  @override
  bool operator ==(Object other) =>
      other is PhotoIndexState &&
      other.done == done &&
      other.total == total &&
      other.textPending == textPending &&
      other.charging == charging;

  @override
  int get hashCode => Object.hash(done, total, textPending, charging);
}
