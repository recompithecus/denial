import 'dart:async';

import 'package:denial_flutter_sdk/photo_search.dart';

/// An in-memory photo index service: answers after [latency], records what
/// it was asked, and can be told the index changed.
class FakePhotoService implements PhotoSearchService {
  FakePhotoService({this.latency = const Duration(milliseconds: 4)});

  Duration latency;
  final Map<String, PhotoAnswer> answers = {};
  final List<String> asked = [];
  int cancels = 0;
  int stateCalls = 0;
  PhotoIndexState index = const PhotoIndexState(
    done: 4,
    total: 4,
    textPending: 0,
    charging: false,
  );
  final _changed = StreamController<void>.broadcast();
  bool closed = false;

  void change() => _changed.add(null);

  @override
  Future<PhotoAnswer> search(String text, int limit) async {
    asked.add('search:$text:$limit');
    await Future<void>.delayed(latency);
    return answers[text] ?? const PhotoAnswer(PhotoSearchStatus.ok, []);
  }

  @override
  Future<PhotoAnswer> similar(String path, int limit) async {
    asked.add('similar:$path');
    await Future<void>.delayed(latency);
    return answers['similar:$path'] ??
        const PhotoAnswer(PhotoSearchStatus.ok, []);
  }

  @override
  Future<PhotoIndexState> state() async {
    stateCalls++;
    return index;
  }

  @override
  Stream<void> get changed => _changed.stream;

  @override
  Future<void> cancel() async => cancels++;

  @override
  Future<void> close() async => closed = true;
}

PhotoHit hit(
  String name, {
  PhotoHitKind kind = PhotoHitKind.description,
  String word = '',
}) => PhotoHit(
  path: '/home/u/Pictures/$name.jpg',
  score: 0.3,
  kind: kind,
  word: word,
);
