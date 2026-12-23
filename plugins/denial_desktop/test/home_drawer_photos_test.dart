import 'dart:io';

import 'package:denial_desktop/src/launcher/photos/home_drawer_photo_preview.dart';
import 'package:denial_desktop/src/widgets/back_gesture_layer.dart';
import 'package:denial_desktop/src/launcher/photos/home_drawer_photo_slivers.dart';
import 'package:denial_desktop/src/launcher/photos/home_drawer_photo_tiles.dart';
import 'package:denial_desktop/src/launcher/widgets/home_drawer_results.dart';
import 'package:denial_desktop/src/launcher/widgets/home_drawer_search_field.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/photo_drawer.dart';

Finder _photo(String path) => find.byWidgetPredicate(
  (widget) => widget is HomeDrawerPhotoTile && widget.hit.path == path,
);

/// Back, as the edge gesture or the Back key gives it to the drawer.
Future<void> _back(WidgetTester tester) async {
  tester
      .widget<MobileBackGestureLayer>(find.byType(MobileBackGestureLayer))
      .onBack!();
  await tester.pump();
}

void main() {
  testWidgets('without the service the drawer keeps today\'s words', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    await pumpPhotoDrawer(tester, folder: folder);
    expect(find.text('Search applications'), findsOneWidget);
    await typeAndWait(tester, 'zzz');
    expect(find.text('No applications found'), findsOneWidget);
    expect(find.byType(HomeDrawerPhotoTile), findsNothing);
  });

  testWidgets('with the service the field says it finds photos too', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    await pumpPhotoDrawer(tester, folder: folder, service: FakePhotoService());
    expect(find.text('Search apps and photos'), findsOneWidget);
  });

  testWidgets('apps show at once in one row next to the field; photos arrive '
      'above them after the typing pause, and the apps do not move', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['map'] = PhotoAnswer(PhotoSearchStatus.ok, [
        photoHit(folder.photo('a')),
        photoHit(folder.photo('b')),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await tester.enterText(find.byType(EditableText), 'map');
    await tester.pump();
    final before = tester.getRect(find.bySemanticsLabel('Maps'));
    expect(find.byType(HomeDrawerPhotoTile), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byType(HomeDrawerPhotoTile), findsNWidgets(2));
    expect(tester.getRect(find.bySemanticsLabel('Maps')), before);
    final field = tester.getRect(find.byType(HomeDrawerSearchField));
    final photo = tester.getRect(find.byType(HomeDrawerPhotoTile).first);
    expect(before.bottom, lessThan(field.top));
    expect(photo.bottom, lessThan(before.top), reason: 'photos above apps');
  });

  testWidgets('turned with the keyboard up: the apps and a whole row of '
      'photos show without scrolling; width pays for the short list', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['map'] = PhotoAnswer(PhotoSearchStatus.ok, [
        for (var i = 0; i < 9; i++) photoHit(folder.photo('m$i')),
      ]);
    await pumpPhotoDrawer(
      tester,
      folder: folder,
      service: service,
      size: const Size(1344, 608),
      keyboard: true,
    );
    await typeAndWait(tester, 'map');
    final app = tester.getRect(find.bySemanticsLabel('Maps'));
    final first = tester.getRect(find.byType(HomeDrawerPhotoTile).first);
    expect(first.top, greaterThanOrEqualTo(48), reason: 'under the status bar');
    expect(first.bottom, lessThan(app.top));
    expect(first.width, lessThan(HomeDrawerPhotoMetrics.tileMaxWidth));
  });

  testWidgets('more apps than a row holds: the row ends in +N, which shows '
      'them all', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final names = [for (var i = 0; i < 9; i++) 'Sapp $i'];
    await pumpPhotoDrawer(
      tester,
      folder: folder,
      service: FakePhotoService(),
      apps: names,
    );
    await typeAndWait(tester, 'sapp');
    // Five columns (the design-language grid): four apps and +5.
    expect(find.bySemanticsLabel('5 more apps'), findsOneWidget);
    expect(find.bySemanticsLabel('Sapp 4'), findsNothing);
    await tester.tap(find.bySemanticsLabel('5 more apps'));
    await tester.pump();
    expect(find.bySemanticsLabel('Sapp 8'), findsOneWidget);
  });

  testWidgets('a text match names its word; a description match does not', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['trail'] = PhotoAnswer(PhotoSearchStatus.ok, [
        photoHit(folder.photo('forest')),
        photoHit(folder.photo('sign'), kind: PhotoHitKind.text, word: 'Trail'),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'trail');
    expect(find.byType(HomeDrawerTextLabel), findsOneWidget);
    expect(find.text('Trail'), findsOneWidget);
  });

  testWidgets('only closest matches: under their label, no ring, and Enter '
      'opens nothing', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['qzx'] = PhotoAnswer(PhotoSearchStatus.ok, [
        for (var i = 0; i < 6; i++)
          photoHit(folder.photo('c$i'), kind: PhotoHitKind.closest),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'qzx');
    expect(find.text('Closest matches'), findsOneWidget);
    expect(find.byType(HomeDrawerPhotoTile), findsNWidgets(6));
    final tiles = tester.widgetList<HomeDrawerPhotoTile>(
      find.byType(HomeDrawerPhotoTile),
    );
    expect(tiles.where((tile) => tile.enterTarget), isEmpty);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settleFiles(tester);
    expect(find.byType(HomeDrawerPhotoPreview), findsNothing);
    expect(find.text('No apps or photos found'), findsNothing);
  });

  testWidgets('an app and only closest photos: the app stays the answer, '
      'three small photos above it', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['files'] = PhotoAnswer(PhotoSearchStatus.ok, [
        for (var i = 0; i < 6; i++)
          photoHit(folder.photo('c$i'), kind: PhotoHitKind.closest),
      ]);
    final log = await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'files');
    expect(find.byType(HomeDrawerPhotoTile), findsNWidgets(3));
    final app = tester.getRect(find.bySemanticsLabel('Files'));
    final photo = tester.getRect(find.byType(HomeDrawerPhotoTile).first);
    // An app column wide (104 lp here), not a photo column (185).
    expect(photo.width, lessThan(120), reason: 'an app tile wide');
    expect(photo.bottom, lessThan(app.top));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(log.launched, ['app:Files.desktop']);
  });

  testWidgets('only clear photos: the best wears the ring and Enter opens '
      'its preview', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final best = folder.photo('dog1');
    final service = FakePhotoService()
      ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [
        photoHit(best),
        photoHit(folder.photo('dog2')),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'dog');
    expect(
      tester.widget<HomeDrawerPhotoTile>(_photo(best)).enterTarget,
      isTrue,
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settleFiles(tester);
    expect(find.byType(HomeDrawerPhotoPreview), findsOneWidget);
    expect(find.text('More like this'), findsOneWidget);
    expect(find.text('Open with\u2026'), findsOneWidget);
  });

  testWidgets('more than nine photos: eight and +N, which shows the rest', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['tree'] = PhotoAnswer(PhotoSearchStatus.ok, [
        for (var i = 0; i < 50; i++) photoHit(folder.photo('t$i')),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'tree');
    expect(find.byType(HomeDrawerPhotoTile), findsNWidgets(8));
    expect(find.bySemanticsLabel('42 more photos'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('42 more photos'));
    await tester.pump();
    expect(find.bySemanticsLabel('42 more photos'), findsNothing);
    expect(find.byType(HomeDrawerPhotoTile), findsAtLeastNWidgets(9));
  });

  testWidgets('nothing found: the photo words only when the service has no '
      'photos at all; with the models busy, today\'s words', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['busy'] = const PhotoAnswer(PhotoSearchStatus.busy, []);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await tester.enterText(find.byType(EditableText), 'qzx');
    await tester.pump();
    // Photos may still find something: no line yet.
    expect(find.byType(HomeDrawerNothingFound), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('No apps or photos found'), findsOneWidget);
    await typeAndWait(tester, 'busy');
    expect(find.text('No applications found'), findsOneWidget);
  });

  testWidgets('busy: text matches still show, with their word, quietly', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      // As on a machine without the models: the index never moves.
      ..index = const PhotoIndexState(
        done: 0,
        total: 8,
        textPending: 8,
        charging: false,
      )
      ..answers['trail'] = PhotoAnswer(PhotoSearchStatus.busy, [
        photoHit(folder.photo('sign'), kind: PhotoHitKind.text, word: 'Trail'),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'trail');
    expect(find.text('Trail'), findsOneWidget);
    expect(find.byType(HomeDrawerPhotoNote), findsNothing);
  });

  testWidgets('the index line: text waiting for a charge, then indexing', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..index = const PhotoIndexState(
        done: 10,
        total: 10,
        textPending: 212,
        charging: false,
      )
      ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [
        photoHit(folder.photo('d')),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'dog');
    expect(
      find.text('Text in 212 new photos is searchable after the next charge.'),
      findsOneWidget,
    );
  });

  testWidgets('Back: preview, then More like this, then the preview it came '
      'from, then the results', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final dog = folder.photo('dog');
    final service = FakePhotoService()
      ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [photoHit(dog)])
      ..answers['similar:$dog'] = PhotoAnswer(PhotoSearchStatus.ok, [
        photoHit(folder.photo('pup'), kind: PhotoHitKind.similar),
      ]);
    await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'dog');
    await tester.tap(_photo(dog));
    await settleFiles(tester);
    expect(find.byType(HomeDrawerPhotoPreview), findsOneWidget);
    await tester.tap(find.text('More like this'));
    await settleFiles(tester);
    expect(service.asked.last, 'similar:$dog');
    expect(find.text('Like this photo'), findsOneWidget);
    expect(find.byType(HomeDrawerPhotoPreview), findsNothing);
    await _back(tester);
    await settleFiles(tester);
    expect(find.byType(HomeDrawerPhotoPreview), findsOneWidget);
    expect(find.text('Like this photo'), findsNothing);
    await _back(tester);
    await settleFiles(tester);
    expect(find.byType(HomeDrawerPhotoPreview), findsNothing);
    expect(_photo(dog), findsOneWidget);
  });

  testWidgets('a pull down on the preview closes the preview, not the '
      'drawer', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final dog = folder.photo('dog');
    final service = FakePhotoService()
      ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [photoHit(dog)]);
    final log = await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'dog');
    await tester.tap(_photo(dog));
    await settleFiles(tester);
    await tester.drag(
      find.byType(HomeDrawerPhotoPreview),
      const Offset(0, 300),
    );
    await settleFiles(tester);
    expect(find.byType(HomeDrawerPhotoPreview), findsNothing);
    expect(log.closes, 0);
  });

  testWidgets('Open with: one chooser at a time; Cancel leaves the preview; '
      'an app that opens closes the drawer', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final dog = folder.photo('dog');
    final service = FakePhotoService()
      ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [photoHit(dog)]);
    var calls = 0;
    var outcome = OpenWithOutcome.cancelled;
    final log = await pumpPhotoDrawer(
      tester,
      folder: folder,
      service: service,
      openWith: (path) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return outcome;
      },
    );
    await typeAndWait(tester, 'dog');
    await tester.tap(_photo(dog));
    await settleFiles(tester);
    await tester.tap(find.text('Open with\u2026'));
    await tester.tap(find.text('Open with\u2026'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(calls, 1);
    expect(find.byType(HomeDrawerPhotoPreview), findsOneWidget);
    expect(log.closes, 0);
    outcome = OpenWithOutcome.opened;
    await tester.tap(find.text('Open with\u2026'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(calls, 2);
    expect(log.closes, 1);
  });

  testWidgets('a photo deleted since the search leaves quietly: no '
      'preview, no chooser', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final gone = folder.photo('gone');
    final service = FakePhotoService()
      ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [
        photoHit(gone),
        photoHit(folder.photo('kept')),
      ]);
    final log = await pumpPhotoDrawer(tester, folder: folder, service: service);
    await typeAndWait(tester, 'dog');
    await tester.runAsync(() => File(gone).delete());
    await tester.tap(_photo(gone));
    await settleFiles(tester);
    expect(find.byType(HomeDrawerPhotoPreview), findsNothing);
    expect(_photo(gone), findsNothing);
    expect(log.opened, isEmpty);
  });

  testWidgets('from the lock screen nothing is asked', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService();
    await pumpPhotoDrawer(
      tester,
      folder: folder,
      service: service,
      locked: true,
    );
    await typeAndWait(tester, 'dog');
    expect(service.asked, isEmpty);
  });

  testWidgets('reduced motion: the preview is there at once', (tester) async {
    final folder = await PhotoFolder.make(tester);
    final dog = folder.photo('dog');
    final service = FakePhotoService()
      ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [photoHit(dog)]);
    await pumpPhotoDrawer(
      tester,
      folder: folder,
      service: service,
      reduceMotion: true,
    );
    await typeAndWait(tester, 'dog');
    await tester.tap(_photo(dog));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('More like this'), findsOneWidget);
  });

  testWidgets('Simplified Chinese: the photo words are translated', (
    tester,
  ) async {
    final folder = await PhotoFolder.make(tester);
    final service = FakePhotoService()
      ..answers['qzx'] = PhotoAnswer(PhotoSearchStatus.ok, [
        photoHit(folder.photo('c'), kind: PhotoHitKind.closest),
      ]);
    await pumpPhotoDrawer(
      tester,
      folder: folder,
      service: service,
      locale: const Locale('zh'),
    );
    expect(find.text('搜索应用和照片'), findsOneWidget);
    await typeAndWait(tester, 'qzx');
    expect(find.text('最接近的结果'), findsOneWidget);
  });

  group('the preview\'s layout is a function of its size', () {
    PhotoPreviewLayout layout(Size size) => PhotoPreviewLayout.of(
      size: size,
      top: 48,
      edge: 22,
      gap: 22,
      bottom: 72,
      button: 60,
      metaLine: 20.8,
    );

    test('upright: two buttons side by side by the thumb, the photo above', () {
      final upright = layout(phoneUpright);
      expect(upright.wide, isFalse);
      expect(upright.more.top, upright.open.top);
      expect(upright.more.right, lessThan(upright.open.left));
      expect(upright.area.bottom, lessThan(upright.meta.top));
      expect(upright.open.bottom, phoneUpright.height - 72);
    });

    for (final size in [const Size(1344, 608), const Size(1280, 800)]) {
      test('wide $size: the photo left, the buttons in a column right', () {
        final wide = layout(size);
        expect(wide.wide, isTrue);
        expect(wide.area.right, lessThan(wide.open.left));
        expect(wide.more.bottom, lessThan(wide.open.top));
        expect(wide.open.bottom, lessThanOrEqualTo(size.height));
        expect(wide.area.top, greaterThanOrEqualTo(48));
      });
    }

    test('a photo fits whole in its area', () {
      final upright = layout(phoneUpright);
      final fitted = upright.fit(const Size(4000, 3000));
      expect(fitted.width, closeTo(upright.area.width, 0.01));
      expect(fitted.height, lessThan(upright.area.height));
    });
  });

  test('the section: closest never mixes, eight and +N past nine', () {
    PhotoResults results(List<PhotoHit> hits) => PhotoResults(
      asked: const PhotoRequest.search('x'),
      answer: PhotoAnswer(PhotoSearchStatus.ok, hits),
      pending: false,
      late: false,
    );
    final many = PhotoSection.of(
      results([for (var i = 0; i < 12; i++) photoHit('/p/$i')]),
      gone: const {},
      expanded: false,
      appsFound: false,
      columns: 3,
    );
    expect(many.photos.length, 8);
    expect(many.more, 4);
    expect(many.enterTarget!.path, '/p/0');
    final closest = PhotoSection.of(
      results([
        for (var i = 0; i < 6; i++)
          photoHit('/p/$i', kind: PhotoHitKind.closest),
      ]),
      gone: const {'/p/0'},
      expanded: false,
      appsFound: true,
      columns: 3,
    );
    expect(closest.closest.map((hit) => hit.path), ['/p/1', '/p/2', '/p/3']);
    expect(closest.enterTarget, isNull);
  });
}
