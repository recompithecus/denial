import 'package:denial_desktop/src/state/phone_split.dart';
import 'package:test/test.dart';

void main() {
  final phone = SplitAxis(1216 / 3, 896);
  final wide = SplitAxis(896, 1216 / 3);
  test('rotate to the corresponding stop and return without drift', () {
    expect(phone.targets, [276, 443, 610]);
    expect(wide.targets, [300, 443, 586]);
    for (final (i, at) in phone.targets.indexed) {
      final share = phone.share(at);
      expect(wide.position(share), wide.targets[i]);
      expect(phone.position(share), at);
    }
  });
  test('fling at 400; dismiss only beyond the outer stop above 600', () {
    expect(phone.release(431, 399), 443);
    expect(phone.release(431, -400), 276);
    expect(phone.release(431, 400), 610);
    expect(phone.release(275, -600), 276);
    expect(phone.release(275, -601), -10);
    expect(phone.release(610, 601), 610);
    expect(phone.release(611, 601), 896);
    expect(phone.release(90, 0), -10);
    expect(phone.release(850, 0), 896);
  });
  test('narrow and near-square panels still allow exit', () {
    for (final axis in [
      SplitAxis(320, 650),
      SplitAxis(500, 501),
      SplitAxis(300, 150),
    ]) {
      expect(axis.targets.toSet(), {axis.middle});
      expect(axis.release(0, 0), -10);
      expect(axis.release(axis.room, 0), axis.length);
    }
  });
  test('only a lower editor lifts, keeping 30% of the top app', () {
    expect(phone.lift(443, 397, true), 310);
    expect(phone.lift(443, 397, false), 0);
    expect(wide.lift(443, 238, true), 0);
  });
  test(
    'swap preserves the deck anchor and ratio, closing either breaks the pair',
    () {
      final pair = const PhoneSplit(17, 29).resize(3115).swap();
      expect(
        (pair.anchor, pair.first, pair.second, pair.share),
        (17, 17, 29, 3115),
      );
      expect(pair.available((id) => id == 17), isNull);
      expect(pair.available((id) => id == 29), isNull);
      expect(pair.available((id) => true), same(pair));
    },
  );
}
