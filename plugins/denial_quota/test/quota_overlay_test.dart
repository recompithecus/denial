import 'package:denial_quota/src/quota_overlay.dart';
import 'package:denial_quota/src/quota_reading.dart';
import 'package:test/test.dart';

import 'support/readings.dart';

final _after = DateTime.utc(2026, 10, 9, 4, 50);
final _before = DateTime.utc(2026, 10, 9, 4, 40);

QuotaPin _pinAt(DateTime at) => ActivePin(
  email: 'spare@example.com',
  mode: PinMode.untilDrained,
  setAt: at,
);

QuotaGroup _codex(QuotaReading read, PinChange change) =>
    withPinChanges(read, {'codex': change}).group('codex')!;

void main() {
  final read = QuotaReading.fromJson(reading(teamResets: codexResets()));
  final pinned = QuotaReading.fromJson(
    reading(codexPin: pin('spare@example.com')),
  );

  test('a confirmed pin shows at once, and moves the work once applied', () {
    final applied = _codex(read, PinSet(_pinAt(_after), applied: true));
    expect(applied.pin!.email, 'spare@example.com');
    expect(applied.inUse!.email, 'spare@example.com');
    final waiting = _codex(read, PinSet(_pinAt(_after), applied: false));
    expect(waiting.pin!.email, 'spare@example.com');
    expect(waiting.inUse!.email, 'team@example.com');
  });

  test('a pin that rests moves no work', () {
    final resting = _codex(
      read,
      PinSet(
        RestingPin(
          email: 'spare@example.com',
          mode: PinMode.untilDrained,
          setAt: _after,
        ),
        applied: true,
      ),
    );
    expect(resting.pin, isA<RestingPin>());
    expect(resting.inUse!.email, 'team@example.com');
  });

  test('a cleared pin is gone', () {
    expect(_codex(pinned, PinCleared(_after)).pin, isNull);
  });

  test('a later reading wins', () {
    expect(_codex(read, PinSet(_pinAt(_before), applied: true)).pin, isNull);
    expect(_codex(pinned, PinCleared(_before)).pin, isNotNull);
  });

  test('the other groups stay as they are', () {
    final changed = withPinChanges(read, {
      'codex': PinSet(_pinAt(_after), applied: true),
    });
    expect(changed.group('claude')!.inUse!.email, 'work@example.com');
    expect(changed.group('claude')!.pin, isNull);
  });

  group('spent refills', () {
    QuotaRefills? team(List<DateTime> at) => accountOf(
      withoutSpent(read, {accountKey('codex', 'TEAM@example.com'): at}),
      'codex',
      'team@example.com',
    ).refills;

    test('go, the first to expire first', () {
      expect(team([_after])!.expiresAt, [
        DateTime.utc(2026, 10, 29, 18, 51, 16),
      ]);
      expect(team([_after, _after]), isNull);
    });

    test('count until a reading after them', () {
      expect(team([_before])!.expiresAt, hasLength(2));
    });
  });
}
