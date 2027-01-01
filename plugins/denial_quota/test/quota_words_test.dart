import 'package:denial_quota/src/quota_words.dart';
import 'package:test/test.dart';

import 'support/readings.dart';

void main() {
  test('writes a time to the nearest minute, on either clock', () {
    final at = DateTime.utc(2026, 10, 9, 7, 39, 59);
    expect(words.time(at), '1:40 AM');
    expect(QuotaWords(clock24: true, local: (at) => at).time(at), '07:40');
    expect(words.time(DateTime.utc(2026, 10, 9, 6)), '12:00 AM');
    expect(words.time(DateTime.utc(2026, 10, 9, 18, 5)), '12:05 PM');
  });

  test('names the day by how far it is', () {
    String day(DateTime at) => words.day(at, now);
    expect(day(DateTime.utc(2026, 10, 9, 5, 30)), '11:30 PM');
    expect(day(DateTime.utc(2026, 10, 10, 20)), 'Sat');
    expect(day(DateTime.utc(2026, 10, 14, 20)), 'Wed');
    // A week on, the weekday would read as today.
    expect(day(DateTime.utc(2026, 10, 15, 20)), 'Oct 15');
    expect(day(DateTime.utc(2026, 10, 22, 16)), 'Oct 22');
  });

  test('names a moment with its time', () {
    String moment(DateTime at) => words.moment(at, now);
    expect(moment(DateTime.utc(2026, 10, 9, 5, 30)), '11:30 PM');
    expect(moment(DateTime.utc(2026, 10, 10, 13, 59, 59)), 'Sat 8:00 AM');
    expect(moment(DateTime.utc(2026, 10, 16, 4, 45)), 'Thu 10:45 PM');
    expect(moment(DateTime.utc(2026, 10, 22, 16)), 'Oct 22, 10:00 AM');
  });

  test('writes a span and an age', () {
    expect(
      const [
        Duration(minutes: 5),
        Duration(hours: 33, minutes: 14),
        Duration(hours: 47),
        Duration(hours: 48),
      ].map(span),
      ['1 hour', '33 hours', '47 hours', '2 days'],
    );
    expect(
      const [
        Duration(seconds: 59),
        Duration(minutes: 3),
        Duration(hours: 2, minutes: 50),
        Duration(days: 3),
      ].map(age),
      ['just now', '3 min ago', '2 h ago', '3 d ago'],
    );
  });
}
