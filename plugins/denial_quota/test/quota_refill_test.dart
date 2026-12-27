import 'package:denial_quota/src/quota_level.dart';
import 'package:denial_quota/src/quota_pace.dart';
import 'package:denial_quota/src/quota_reading.dart';
import 'package:denial_quota/src/quota_refill.dart';
import 'package:test/test.dart';

import 'support/readings.dart';

QuotaReading _reading({
  Map<String, Object?>? claude,
  Map<String, Object?>? codex,
}) => QuotaReading.fromJson(reading(workResets: claude, teamResets: codex));

RefillPreview? _claude(Map<String, Object?> resets) => refillPreview(
  accountOf(_reading(claude: resets), 'claude', 'work@example.com'),
  now,
);

RefillPreview? _codex(Map<String, Object?> resets) => refillPreview(
  accountOf(_reading(codex: resets), 'codex', 'team@example.com'),
  now,
);

void main() {
  test('Claude fills the named windows and keeps their dates', () {
    final preview = _claude(claudeResets())!;
    expect(preview.before.map((window) => window.id), [
      'five_hour',
      'seven_day',
    ]);
    expect(preview.after.map((window) => window.remaining), [100, 100]);
    expect(
      preview.after.map((window) => window.resetsAt),
      preview.before.map((window) => window.resetsAt),
    );
    // A full week with a day to spend it is credit that expires unspent.
    expect(standing(preview.after.last, now), Standing.over);
    expect(preview.longest, 1);
    expect(preview.hold, isNull);
  });

  test('Codex fills and starts the week over', () {
    final preview = _codex(codexResets())!;
    expect(preview.restarts, isTrue);
    expect(preview.count, 2);
    expect(preview.after.single.resetsAt, now.add(const Duration(days: 7)));
    expect(standing(preview.after.single, now), Standing.even);
  });

  test('expired refills do not count', () {
    final preview = _codex(
      codexResets(expiresAt: ['2026-10-01T00:00:00Z', '2026-10-29T18:51:16Z']),
    )!;
    expect(preview.count, 1);
    expect(preview.expiresAt, DateTime.utc(2026, 10, 29, 18, 51, 16));
    expect(_codex(codexResets(expiresAt: ['2026-10-01T00:00:00Z'])), isNull);
  });

  test('nothing to fill, no refill', () {
    QuotaAccount full(String resets) => QuotaReading.fromJson({
      ...reading(),
      'providers': [
        {
          'id': 'codex',
          'name': 'Codex',
          'accounts': [
            account(
              'a@example.com',
              windows: [window('seven_day', 100, resets)],
              resets: codexResets(),
            ),
          ],
        },
      ],
    }).group('codex')!.accounts.single;
    expect(refillPreview(full('2026-10-14T00:00:00Z'), now), isNull);
    // Neither does one without refills.
    expect(
      refillPreview(accountOf(_reading(), 'claude', 'work@example.com'), now),
      isNull,
    );
  });

  test("a refill of Fable alone fills Fable's week", () {
    final preview = _claude(
      claudeResets(clears: ['seven_day_overage_included']),
    )!;
    expect(preview.before.single.id, 'weekly_fable');
    expect(_claude(claudeResets(clears: ['something_else'])), isNull);
  });

  test('says why the service would refuse', () {
    expect(_codex(codexResets(applicable: 0))!.hold, isA<RefillTooEarly>());
    expect(_codex(codexResets(applicable: null))!.hold, isNull);
    final cooling = _claude(
      claudeResets(cooldownUntil: '2026-10-09T18:00:00Z'),
    )!.hold;
    expect((cooling! as RefillCooldown).until, DateTime.utc(2026, 10, 9, 18));
    expect(
      _claude(claudeResets(cooldownUntil: '2026-10-09T01:00:00Z'))!.hold,
      isNull,
    );
  });

  test('a refill is about to expire from three days on', () {
    final edge = now.add(refillSoon);
    expect(expiresSoon(edge, now), isTrue);
    expect(
      expiresSoon(edge.add(const Duration(milliseconds: 1)), now),
      isFalse,
    );
  });

  group('the tile', () {
    test('takes the lowest week among the accounts in use', () {
      expect(lowestWeek(_reading()), 17);
      expect(
        lowestWeek(
          QuotaReading.fromJson(reading(claudeInUse: 'home@example.com')),
        ),
        62,
      );
      expect(
        lowestWeek(
          QuotaReading.fromJson(reading(claudeInUse: '', codexInUse: '')),
        ),
        isNull,
      );
    });

    test('counts the refills of every account, the first first', () {
      expect(
        allRefills(_reading(claude: claudeResets(), codex: codexResets()), now),
        [
          DateTime.utc(2026, 10, 10, 20),
          DateTime.utc(2026, 10, 22, 16),
          DateTime.utc(2026, 10, 29, 18, 51, 16),
        ],
      );
    });

    test('knows a pin in force', () {
      expect(anyPin(_reading(), now), isFalse);
      expect(
        anyPin(
          QuotaReading.fromJson(reading(codexPin: pin('spare@example.com'))),
          now,
        ),
        isTrue,
      );
      final over = pin(
        'spare@example.com',
        mode: 'hours12',
        expiresAt: '2026-10-09T04:00:00Z',
      );
      expect(
        anyPin(QuotaReading.fromJson(reading(codexPin: over)), now),
        isFalse,
      );
    });
  });
}
