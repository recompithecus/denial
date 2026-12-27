import 'package:denial_quota/src/quota_pace.dart';
import 'package:denial_quota/src/quota_reading.dart';
import 'package:test/test.dart';

QuotaWindow _window(
  String id, {
  double remaining = 50,
  DateTime? resetsAt,
  int? seconds,
  String name = 'Name',
}) => QuotaWindow(
  id: id,
  name: name,
  remaining: remaining,
  resetsAt: resetsAt,
  length: seconds == null ? null : Duration(seconds: seconds),
);

void main() {
  test('orders windows shortest first, and new ones as they come', () {
    List<String> order(List<String> ids) =>
        orderedWindows(ids.map(_window)).map((window) => window.id).toList();
    expect(order(['seven_day', 'five_hour']), ['five_hour', 'seven_day']);
    expect(order(['weekly_fable', 'monthly', 'seven_day', 'five_hour']), [
      'five_hour',
      'seven_day',
      'weekly_fable',
      'monthly',
    ]);
  });

  test('names a window by its label or its own length', () {
    expect(windowLabel(_window('five_hour')), '5h');
    expect(windowLabel(_window('seven_day')), '7d');
    expect(windowLabel(_window('five_hour', seconds: 7200)), '2h');
    expect(windowLabel(_window('seven_day', seconds: 30 * 86400)), '30d');
    expect(windowLabel(_window('weekly_fable', seconds: 604800)), 'Fable');
    expect(windowLabel(_window('monthly', name: 'Month')), 'Month');
    expect(
      windowLabel(_window('five_hour', seconds: 5400, name: 'Short')),
      'Short',
    );
  });

  test('writes a countdown in one unit', () {
    expect(
      const [
        Duration(minutes: 45),
        Duration(seconds: 5),
        Duration(minutes: 90),
        Duration(hours: 38),
        Duration(hours: 65),
        Duration.zero,
      ].map(countdown),
      ['45m', '1m', '2h', '2d', '3d', 'now'],
    );
  });

  test('an even spend leaves the share of the window still to run', () {
    final now = DateTime.utc(2026, 9, 20, 0, 45);
    expect(
      evenSpend(
        _window('five_hour', resetsAt: DateTime.utc(2026, 9, 20, 3, 15)),
        now,
      ),
      50,
    );
    expect(
      evenSpend(
        _window(
          'weekly_fable',
          seconds: 604800,
          resetsAt: DateTime.utc(2026, 9, 23, 0, 45),
        ),
        now,
      ),
      closeTo(300 / 7, 1e-9),
    );
    // No length, no reset, and a reset that has passed.
    expect(
      evenSpend(_window('monthly', resetsAt: DateTime.utc(2027)), now),
      null,
    );
    expect(evenSpend(_window('five_hour'), now), null);
    expect(evenSpend(_window('five_hour', resetsAt: now), now), null);
  });

  group('standing', () {
    final now = DateTime.utc(2026, 9, 22);
    // Half the week is left, so an even spend leaves 50.
    final resetsAt = DateTime.utc(2026, 9, 25, 12);
    Standing at(double remaining) => standing(
      _window('seven_day', remaining: remaining, resetsAt: resetsAt),
      now,
    );

    test('has the same margin on both sides', () {
      expect([57.0, 58.0, 43.0, 42.0].map(at), [
        Standing.even,
        Standing.over,
        Standing.even,
        Standing.short,
      ]);
    });

    test('is short when nothing is left, whatever the pace', () {
      expect(at(0), Standing.short);
      expect(standing(_window('monthly', remaining: 0), now), Standing.short);
    });

    test('is even without a pace', () {
      expect(standing(_window('monthly', remaining: 40), now), Standing.even);
      expect(
        standing(
          _window(
            'seven_day',
            remaining: 40,
            resetsAt: DateTime.utc(2026, 9, 21),
          ),
          now,
        ),
        Standing.even,
      );
    });

    test('does not call a window that just reset short', () {
      expect(
        standing(
          _window(
            'seven_day',
            remaining: 99,
            resetsAt: DateTime.utc(2026, 9, 28, 23, 59),
          ),
          now,
        ),
        Standing.even,
      );
    });
  });
}
