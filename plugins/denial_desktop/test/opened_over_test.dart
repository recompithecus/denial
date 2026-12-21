import 'package:denial_desktop/src/state/left_app.dart';
import 'package:denial_desktop/src/state/opened_over.dart';
import 'package:test/test.dart';

void main() {
  // App 1 is in front, app 4 behind it; the shell opens the editor over 1.
  const opened = OpenedOver(app: 1, before: {1, 4});

  test('a new window is the one opened over the app in front', () {
    expect(opened.parentOf(9), 1);
    expect(opened.parentOf(4), isNull);
    expect(opened.parentOf(1), isNull);
  });

  test('once its window is seen, later windows are apps of their own', () {
    final seen = opened.seen({1, 4, 9});
    expect(seen.window, 9);
    expect(seen.parentOf(9), 1);
    expect(seen.parentOf(10), isNull);
    expect(seen.seen({1, 4, 9, 10}).window, 9);
  });

  // Records compare their sets by identity: compare the fields.
  void expectLeft(LeftApps left, List<int> minimize, Set<int> held) {
    expect(left.minimize, minimize);
    expect(left.held, held);
  }

  LeftApps leave(OpenedOver over, int? previous, int? front, Set<int> held) =>
      leaveApps(
        previous: previous,
        front: front,
        held: held,
        parentOf: over.parentOf,
      );

  test('the app in front runs on behind the editor, as behind a dialog', () {
    // Before: an app left for another app is minimized.
    expectLeft(
      leaveApps(previous: 1, front: 9, held: {}, parentOf: (_) => null),
      [1],
      {},
    );
    expectLeft(leave(opened, 1, 9, {}), [], {1});
  });

  test('home from the editor leaves both', () {
    final seen = opened.seen({1, 4, 9});
    expectLeft(leave(seen, 9, null, {1}), [1, 9], {});
  });

  test('closing the editor brings the app back to front', () {
    final seen = opened.seen({1, 4, 9});
    expect(seen.closedIn({1, 4, 9}), isFalse);
    expect(seen.returnTo(open: {1, 4}, minimized: {4}, front: null), 1);
    // Already in front again, as when the compositor activated it.
    expect(seen.returnTo(open: {1, 4}, minimized: {4}, front: 1), 1);
  });

  test('the app is not brought back over what replaced it', () {
    final seen = opened.seen({1, 4, 9});
    expect(seen.returnTo(open: {1, 4}, minimized: {}, front: 4), isNull);
    expect(seen.returnTo(open: {1, 4}, minimized: {1}, front: null), isNull);
    expect(seen.returnTo(open: {4}, minimized: {}, front: null), isNull);
    // Its window never appeared: nothing closed.
    expect(opened.returnTo(open: {1, 4}, minimized: {}, front: null), isNull);
  });
}
