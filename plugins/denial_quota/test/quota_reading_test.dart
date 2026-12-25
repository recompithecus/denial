import 'dart:convert';

import 'package:denial_quota/src/quota_reading.dart';
import 'package:test/test.dart';

import 'support/readings.dart';

Object? _json(Object? value) => jsonDecode(jsonEncode(value));

QuotaPin? _claudePin(Object? override) => QuotaReading.fromJson(
  _json(reading(claudePin: override as Map<String, Object?>?)),
).group('claude')!.pin;

void main() {
  test('reads the groups, and pins only Claude and Codex', () {
    final read = QuotaReading.fromJson(_json(reading()));
    expect(read.updatedAt, DateTime.utc(2026, 10, 9, 4, 44, 12));
    expect(read.groups.map((group) => group.id), [
      'antigravity',
      'claude',
      'codex',
      'openrouter',
    ]);
    expect(read.pinnable.map((group) => group.id), ['claude', 'codex']);
    expect(read.group('claude')!.inUse!.email, 'work@example.com');
    expect(read.group('openrouter')!.rotating, isTrue);
  });

  test('a rotating Codex has no account to pin', () {
    final json = reading();
    ((json['providers']! as List)[2] as Map)['routing'] = 'rotating';
    expect(
      QuotaReading.fromJson(_json(json)).pinnable.map((group) => group.id),
      ['claude'],
    );
  });

  test('refuses what it cannot read', () {
    Map<String, Object?> broken(void Function(Map<String, Object?>) change) {
      final json = _json(reading())! as Map<String, Object?>;
      final claude = (json['providers']! as List)[1] as Map;
      final work = (claude['accounts'] as List).first as Map;
      change((work['windows'] as List).first as Map<String, Object?>);
      return json;
    }

    for (final json in <Object?>[
      null,
      'text',
      {...reading(), 'version': 2},
      {...reading(), 'updatedAt': 'soon'},
      {...reading(), 'providers': null},
      broken((window) => window['remainingPercent'] = 101),
      broken((window) => window['usedPercent'] = -1),
      broken((window) => window['resetsAt'] = 'soon'),
      broken((window) => window.remove('id')),
    ]) {
      expect(
        () => QuotaReading.fromJson(json),
        throwsA(isA<QuotaFormatException>()),
      );
    }
  });

  test('a length that makes no sense is no length', () {
    final json = _json(reading())! as Map<String, Object?>;
    final claude = (json['providers']! as List)[1] as Map;
    final work = (claude['accounts'] as List).first as Map;
    ((work['windows'] as List).first as Map)['lengthSeconds'] = -5;
    expect(
      accountOf(
        QuotaReading.fromJson(json),
        'claude',
        'work@example.com',
      ).windows.first.length,
      isNull,
    );
  });

  group('a pin', () {
    test('until drained has no end', () {
      final read = _claudePin(pin('work@example.com'))!;
      expect(read.mode, PinMode.untilDrained);
      expect(read.expiresAt, isNull);
      expect(read.resting, isFalse);
      expect(read.inForce(DateTime.utc(2030)), isTrue);
    });

    test('for 12 hours is over at its end, while it is still listed', () {
      final read = _claudePin(
        pin(
          'work@example.com',
          mode: 'hours12',
          expiresAt: '2026-10-09T16:45:00Z',
        ),
      )!;
      expect(read.mode, PinMode.hours12);
      final end = DateTime.utc(2026, 10, 9, 16, 45);
      expect(
        read.inForce(end.subtract(const Duration(milliseconds: 1))),
        isTrue,
      );
      expect(read.inForce(end), isFalse);
    });

    test('rests, with or without a time to come back', () {
      final timed = _claudePin(
        pin(
          'work@example.com',
          state: 'resting',
          backAt: '2026-10-09T07:40:00Z',
        ),
      )!;
      expect(timed.resting, isTrue);
      expect(timed.backAt, DateTime.utc(2026, 10, 9, 7, 40));
      final open = _claudePin(pin('work@example.com', state: 'resting'))!;
      expect(open.resting, isTrue);
      expect(open.backAt, isNull);
    });

    test('from a router without modes is one for 12 hours', () {
      final read = _claudePin({
        'email': 'work@example.com',
        'setAt': '2026-10-09T04:00:00Z',
        'expiresAt': '2026-10-09T16:00:00Z',
      })!;
      expect(read.mode, PinMode.hours12);
    });

    test('that cannot be read is left out, and the reading stays', () {
      for (final bad in [
        {...pin('work@example.com'), 'mode': 'forever'},
        {...pin('work@example.com'), 'setAt': 'then'},
        pin('work@example.com', expiresAt: 'later'),
        pin('work@example.com', mode: 'hours12'),
        pin(''),
      ]) {
        expect(_claudePin(bad), isNull, reason: '$bad');
      }
      expect(_claudePin(null), isNull);
    });
  });

  test('refills that cannot be read, or are none, are left out', () {
    QuotaRefills? refills(Map<String, Object?> resets) => accountOf(
      QuotaReading.fromJson(_json(reading(workResets: resets))),
      'claude',
      'work@example.com',
    ).refills;

    expect(refills(claudeResets())!.expiresAt, hasLength(1));
    expect(refills({...claudeResets(), 'expiresAt': 'soon'}), isNull);
    expect(refills({...claudeResets(), 'expiresAt': <String>[]}), isNull);
    expect(refills({...claudeResets(), 'restartsWindows': null}), isNull);
    final vague = refills({
      ...claudeResets(),
      'applicableCount': 'some',
      'cooldownUntil': 'later',
      'clears': null,
    })!;
    expect(
      (vague.applicableCount, vague.cooldownUntil, vague.clears),
      (null, null, null),
    );
  });
}
