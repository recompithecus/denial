import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/shell.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_quota/denial_quota.dart';
import 'package:denial_quota/src/quota_controller.dart';
import 'package:denial_quota/src/quota_glyphs.dart';
import 'package:denial_quota/src/quota_press.dart';
import 'package:denial_quota/src/quota_reading.dart';
import 'package:denial_quota/src/quota_router.dart';
import 'package:denial_quota/src/quota_rows.dart';
import 'package:denial_quota/src/quota_tile.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../plugins/denial_quota/test/support/readings.dart';

// The plugin over fixtures: what the page and the tile say of a reading, and
// what a press sends. The transport is the test's own, so nothing here can
// pin an account or spend a refill.

const _requestId = '0b8c7d0e-6a1f-4c2b-9d3e-1f2a3b4c5d6e';
const _otherId = '1b8c7d0e-6a1f-4c2b-9d3e-1f2a3b4c5d6e';

QuotaState _state(
  Map<String, Object?> json, {
  QuotaLink link = QuotaLink.online,
  DateTime? at,
}) => QuotaState(
  link: link,
  now: at ?? now,
  read: QuotaReading.fromJson(json),
  readAt: now,
);

/// Each row in short: what a reader sees, card by card.
List<String> _seen(QuotaState state) => [
  for (final row in quotaRows(state, words))
    switch (row) {
      SettingsHeading() => '# ${row.label} | ${row.trailing}',
      SettingsMeters() => [
        row.label,
        if (row.description.isNotEmpty) '(${row.description})',
        for (final bar in row.bars)
          '${bar.label} ${bar.value} ${bar.reset} ${bar.tone.name}',
      ].join(' | '),
      SettingsButtons() => [
        for (final button in row.buttons)
          '${button.selected ? '*' : ''}${button.label}'
              '${button.enabled ? '' : ' off'}',
      ].join(' / '),
      SettingsAction() =>
        '${row.label} ${row.note} ${row.noteTone.name}'
            '${row.button.enabled ? '' : ' off'}',
      SettingsNotice() => '! ${row.text}',
      _ => fail('a row the page does not have: $row'),
    },
];

SettingsConfirmation _sheet(Map<String, Object?> json) => quotaRows(
  _state(json),
  words,
).whereType<SettingsAction>().single.confirmation!;

/// A router that answers from fixtures and keeps what it was sent.
class _Router {
  Object? answer;
  int status = 200;
  bool reachable = true;
  Map<String, Object?> now = reading(
    workResets: claudeResets(),
    teamResets: codexResets(applicable: 0),
  );
  final sent = <RouterRequest>[];
  int reads = 0;

  Future<RouterResponse> call(RouterRequest request) async {
    if (!reachable) throw const SocketException('unreachable');
    if (request.method == 'GET') {
      reads++;
      return (status: 200, body: jsonDecode(jsonEncode(now)) as Object?);
    }
    sent.add(request);
    return (status: status, body: answer);
  }
}

/// The router's address, which a test can take away.
class _Address extends Notifier<String> {
  @override
  String build() => 'https://router.example/quota';

  void type(String text) => state = text;
}

final _typed = NotifierProvider<_Address, String>(_Address.new);

class _Bridge extends DenialBridge {
  String published = '';
  final events = StreamController<DenialPluginPageEvent>.broadcast(sync: true);

  @override
  void publishSettingsPages(String pagesJson) => published = pagesJson;

  @override
  Stream<DenialPluginPageEvent> get pluginPageEvents => events.stream;
}

ProviderContainer _container(
  _Router router, {
  DateTime Function()? clock,
  DenialBridge? bridge,
}) {
  final container = ProviderContainer(
    overrides: [
      routerAddressProvider.overrideWithValue(
        RouterAt(Uri.parse('https://router.example/quota')),
      ),
      routerTransportProvider.overrideWithValue(router.call),
      quotaClockProvider.overrideWithValue(clock ?? () => now),
      if (bridge != null) denialBridgeProvider.overrideWithValue(bridge),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<SettingsPressAnswer> _press(
  QuotaController quota,
  String row,
  String action, {
  String requestId = _requestId,
}) => pressQuota(
  quota,
  SettingsPress(row: row, action: action, requestId: requestId),
  words: words,
);

void main() {
  group('the page', () {
    test('without pins', () {
      expect(
        _seen(
          _state(
            reading(workResets: claudeResets(), teamResets: codexResets()),
          ),
        ),
        [
          '# Claude | Now on work',
          'work | 5h 73 3h warning | 7d 17 1d none | Fable 55 1d warning',
          'Pin',
          '1 refill by Oct 22 none',
          'home | 7d 100 7d none',
          'Pin',
          '# Codex | Now on team',
          'team | 7d 62 5d bad',
          'Pin',
          '2 refills by Sat warning',
          'spare | 7d 100 7d none',
          'Pin',
        ],
      );
    });

    test('with a pin of each kind', () {
      final seen = _seen(
        _state(
          reading(
            claudePin: pin('work@example.com'),
            codexInUse: 'spare@example.com',
            codexPin: pin(
              'Spare@example.com',
              mode: 'hours12',
              expiresAt: '2026-10-09T16:45:00Z',
            ),
          ),
        ),
      );
      expect(seen[1], startsWith('work | 5h'));
      expect(seen[2], '*Until drained / 12 hours / Unpin');
      expect(seen, contains('# Codex | Now on spare'));
      expect(seen, contains('spare | (Until 10:45 AM) | 7d 100 7d none'));
      expect(seen.last, 'Until drained / *12 hours / Unpin');
    });

    test('while a pin rests, with and without a time', () {
      Map<String, Object?> resting(String? backAt) => reading(
        claudeInUse: 'home@example.com',
        workFiveHour: 0,
        // The router cannot use it now.
        workAvailable: false,
        claudePin: pin('work@example.com', state: 'resting', backAt: backAt),
      );
      final timed = _seen(_state(resting('2026-10-09T07:39:59Z')));
      expect(timed.first, '# Claude | Now on home');
      expect(timed[1], startsWith('work | (Back at 1:40 AM) | 5h 0 3h bad'));
      // Its mode can change while it rests.
      expect(timed[2], '*Until drained / 12 hours / Unpin');
      expect(_seen(_state(resting(null)))[1], startsWith('work | (Resting)'));
    });

    test('of an account that Codex refuses before it is empty', () {
      final json = reading(
        codexInUse: 'spare@example.com',
        codexPin: pin('team@example.com', state: 'resting'),
      );
      final codex = (json['providers']! as List)[2] as Map;
      ((codex['accounts'] as List).first as Map)['available'] = false;
      final seen = _seen(_state(json));
      expect(seen, contains('team | (Resting) | 7d 62 5d bad'));
      // With a week only, the router ends the pin: nothing is left of it.
      codex.remove('override');
      expect(
        _seen(_state(json)),
        containsAllInOrder(['team | 7d 62 5d bad', 'Pin off']),
      );
    });

    test('without an account in use, and with none that can be read', () {
      final seen = _seen(_state(reading(claudeInUse: '')));
      expect(seen.first, '# Claude | Auto');
      expect(seen.where((row) => row.contains('old')), isEmpty);
      final pinned = _seen(_state(reading(codexPin: pin('old@example.com'))));
      expect(pinned.last, '*Until drained / 12 hours / Unpin');
      expect(pinned[pinned.length - 2], 'old');
    });

    test('names accounts whole where the short names are the same', () {
      final group = QuotaReading.fromJson({
        ...reading(),
        'providers': [
          {
            'id': 'codex',
            'name': 'Codex',
            'accounts': [
              account('me@work.example'),
              account('me@home.example'),
              account('other@work.example'),
            ],
          },
        ],
      }).group('codex')!;
      expect(group.accounts.map((account) => accountName(group, account)), [
        'me@work.example',
        'me@home.example',
        'other',
      ]);
    });

    test('offline keeps the last reading and takes no press', () {
      final state = _state(
        reading(workResets: claudeResets(), claudePin: pin('work@example.com')),
        link: QuotaLink.offline,
        at: now.add(const Duration(minutes: 3)),
      );
      final seen = _seen(state);
      expect(seen.first, '! Offline, last read 3 min ago');
      expect(seen, contains('*Until drained off / 12 hours off / Unpin off'));
      expect(seen, contains('1 refill by Oct 22 none off'));
      expect(seen, contains('Pin off'));
    });

    test('says why it has no reading', () {
      String only(QuotaLink link) =>
          _seen(QuotaState(link: link, now: now)).single;
      expect(only(QuotaLink.starting), '! Reading quota…');
      expect(only(QuotaLink.offline), '! Offline');
      expect(only(QuotaLink.badAddress), '! Check the router URL');
      expect(only(QuotaLink.noAddress), '! Set the router address');
    });

    test('says when the router itself stopped reading', () {
      final seen = _seen(_state(reading(updatedAt: '2026-10-09T04:33:00Z')));
      expect(seen.first, '! Last read 12 min ago');
      expect(seen, contains('Pin off'));
    });
  });

  group('the sheet', () {
    test('of Claude, which keeps its date', () {
      final sheet = _sheet(reading(workResets: claudeResets()));
      expect(sheet.title, 'Refill Claude, work?');
      expect(
        sheet.line,
        'Still resets Sat 8:00 AM. You have 33 hours to use it.',
      );
      expect(sheet.before.map((bar) => (bar.label, bar.value)), [
        ('5h', '73'),
        ('7d', '17'),
      ]);
      expect(sheet.after.map((bar) => (bar.value, bar.reset, bar.added)), [
        ('100', '3h', 27),
        ('100', '1d', 83),
      ]);
      expect(sheet.after.last.tone, SettingsTone.warning);
      expect(sheet.before.last.pace, closeTo(19.8, 0.1));
      expect(sheet.held, isNull);
      expect(sheet.confirmLabel, 'Refill');
    });

    test('of Codex, which starts over', () {
      final sheet = _sheet(reading(teamResets: codexResets()));
      expect(sheet.title, 'Refill Codex, team?');
      expect(sheet.line, 'Next reset moves from Tue to Thu 10:45 PM.');
      expect(sheet.after.single.reset, '7d');
      expect(sheet.after.single.pace, 100);
    });

    test('that holds its button', () {
      expect(
        _sheet(reading(teamResets: codexResets(applicable: 0))).held,
        "Codex won't take a refill yet.\nTry again when it's nearly empty.",
      );
      expect(
        _sheet(
          reading(
            workResets: claudeResets(cooldownUntil: '2026-10-09T18:00:00Z'),
          ),
        ).held,
        "Claude won't take a refill before Fri 12:00 PM.",
      );
    });
  });

  group('the tile', () {
    QuickTileState tile(Map<String, Object?> json, {QuotaLink? link}) =>
        quotaTileState(_state(json, link: link ?? QuotaLink.online), words);

    test('has the lowest week, and says it', () {
      final state = tile(reading());
      expect(state.icon, quotaLevelGlyph(17));
      expect((state.title, state.subtitle), ('Quota', '17% left'));
      expect((state.active, state.tint), (false, QuickTileTint.plain));
    });

    test('is tinted for a refill, and amber for one about to expire', () {
      final refill = tile(reading(workResets: claudeResets()));
      expect(refill.tint, QuickTileTint.accent);
      expect(refill.subtitle, '17% left, 1 refill by Oct 22');
      expect(refill.active, isFalse);
      final soon = tile(
        reading(workResets: claudeResets(), teamResets: codexResets()),
      );
      expect(soon.tint, QuickTileTint.warning);
      expect(soon.subtitle, '17% left, 3 refills by Sat');
    });

    test('is lit by a pin', () {
      final state = tile(reading(codexPin: pin('spare@example.com')));
      expect(state.active, isTrue);
      expect(state.subtitle, '17% left, pinned');
      // Its colour would mean a refill.
      expect(state.tint, QuickTileTint.plain);
      final banked = tile(
        reading(codexPin: pin('spare@example.com'), workResets: claudeResets()),
      );
      expect((banked.active, banked.tint), (true, QuickTileTint.accent));
    });

    test('is plain when offline, with the last level', () {
      final state = tile(
        reading(workResets: claudeResets()),
        link: QuotaLink.offline,
      );
      expect((state.title, state.subtitle), ('Quota offline', null));
      expect(state.tint, QuickTileTint.plain);
      expect(state.icon, quotaLevelGlyph(17));
      final pinned = tile(
        reading(codexPin: pin('spare@example.com')),
        link: QuotaLink.offline,
      );
      expect((pinned.active, pinned.tint), (true, QuickTileTint.plain));
    });

    test('is empty only at 0 and full only at 100', () {
      expect(quotaLevelGlyph(0), isNot(quotaLevelGlyph(0.4)));
      expect(quotaLevelGlyph(100), isNot(quotaLevelGlyph(99.8)));
      expect(quotaLevelGlyph(60), quotaLevelGlyph(61));
    });
  });

  group('a press', () {
    Future<(QuotaController, _Router, ProviderContainer)> online() async {
      final router = _Router();
      final container = _container(router);
      final quota = container.read(quotaProvider.notifier);
      await quota.refresh();
      return (quota, router, container);
    }

    Map<String, Object?> set(String email, {String mode = 'until_drained'}) => {
      'result': 'set',
      'provider': 'codex',
      'applied': true,
      ...pin(
        email,
        mode: mode,
        setAt: '2026-10-09T04:45:00Z',
        expiresAt: mode == 'hours12' ? '2026-10-09T16:45:00Z' : null,
      ),
    };

    test('pins, and the page shows it at once', () async {
      final (quota, router, container) = await online();
      router.answer = set('spare@example.com');
      const row = 'codex/spare@example.com/pin';
      final answer = await _press(quota, row, 'pin');
      expect(answer.outcome, SettingsPressOutcome.done);
      // Without its mode the router would take it for 12 hours.
      expect(router.sent.single.body, {
        'provider': 'codex',
        'email': 'spare@example.com',
        'mode': 'until_drained',
      });
      expect(
        _seen(container.read(quotaProvider)),
        contains('# Codex | Now on spare'),
      );
      router.answer = set('spare@example.com', mode: 'hours12');
      await _press(quota, row, 'hours12');
      expect((router.sent.last.body! as Map)['mode'], 'hours12');
      router.answer = {'result': 'cleared', 'provider': 'codex'};
      await _press(quota, row, 'unpin');
      expect(router.sent.last.method, 'DELETE');
      expect(container.read(quotaProvider).reading!.group('codex')!.pin, null);
    });

    test('that the router refuses says why in our words', () async {
      final (quota, router, container) = await online();
      const said = {
        PinRefusal.invalidRequest: "The router can't read this request.",
        PinRefusal.confirmationRequired: "The router can't read this request.",
        PinRefusal.originRejected: "The router doesn't allow this phone.",
        PinRefusal.accountNotFound: 'That account is gone.',
        PinRefusal.ambiguousAccount: 'That account is signed in twice.',
        PinRefusal.unavailable: 'That account has no quota right now.',
        PinRefusal.unsupportedProvider: "Codex accounts can't be pinned.",
      };
      for (final why in PinRefusal.values) {
        if (why.wire == null) continue;
        router
          ..status = 409
          ..answer = {'result': why.wire, 'message': 'For the log.'};
        for (final action in ['pin', 'unpin']) {
          final answer = await _press(
            quota,
            'codex/spare@example.com/pin',
            action,
          );
          expect(answer.outcome, SettingsPressOutcome.refused);
          expect(answer.message, said[why], reason: '$why');
        }
      }
      expect(container.read(quotaProvider).reading!.group('codex')!.pin, null);
    });

    test('that refills and is refused says why in our words', () async {
      final (quota, router, container) = await online();
      const said = {
        RefillRefusal.invalidRequest: "The router can't read this request.",
        RefillRefusal.confirmationRequired:
            "The router can't read this request.",
        RefillRefusal.originRejected: "The router doesn't allow this phone.",
        RefillRefusal.accountNotFound: 'That account is gone.',
        RefillRefusal.ambiguousAccount: 'That account is signed in twice.',
        RefillRefusal.unavailable: "There's no refill to use right now.",
        RefillRefusal.notLimited: "Claude won't take a refill yet.\nTry again when it's nearly empty.",
        RefillRefusal.cooldown:
            "Claude won't take a refill yet.\nTry again later.",
        RefillRefusal.ineligible: "That account can't use refills.",
        RefillRefusal.requestConflict: 'Open the refill again.',
        RefillRefusal.earlierPending:
            "An earlier refill hasn't had a clear answer yet.",
        RefillRefusal.loginRejected: 'Claude needs you to sign in again.',
      };
      for (final why in RefillRefusal.values) {
        if (why.wire == null) continue;
        router
          ..status = why == RefillRefusal.loginRejected ? 502 : 409
          ..answer = {
            'result': why.wire,
            'message': 'For the log.',
            'replayed': false,
          };
        final answer = await _press(
          quota,
          'claude/work@example.com/refill',
          'refill',
        );
        expect(answer.outcome, SettingsPressOutcome.refused);
        expect(answer.message, said[why], reason: '$why');
      }
      expect(
        _seen(container.read(quotaProvider)),
        contains('1 refill by Oct 22 none'),
      );
    });

    test('that makes no sense any more sends nothing', () async {
      final (quota, router, _) = await online();
      for (final (row, action) in const [
        ('codex/gone@example.com/pin', 'pin'),
        ('codex/spare@example.com/pin', 'explode'),
        ('gone', 'pin'),
        ('claude/gone@example.com/refill', 'refill'),
        // Full, and without a refill.
        ('claude/home@example.com/refill', 'refill'),
        // Held by Codex.
        ('codex/team@example.com/refill', 'refill'),
      ]) {
        final answer = await _press(quota, row, action);
        expect(answer.outcome, SettingsPressOutcome.refused, reason: row);
        expect(answer.message, isNotEmpty);
      }
      expect(
        (await _press(
          quota,
          'claude/work@example.com/refill',
          'refill',
          requestId: 'NOT-A-UUID',
        )).outcome,
        SettingsPressOutcome.refused,
      );
      router.reachable = false;
      await quota.refresh();
      for (final (row, action) in const [
        ('codex/spare@example.com/pin', 'pin'),
        ('claude/work@example.com/refill', 'refill'),
      ]) {
        expect((await _press(quota, row, action)).message, contains("Can't"));
      }
      expect(router.sent, isEmpty);
    });

    test('refills once, and the refill is gone from the page', () async {
      final (quota, router, container) = await online();
      router.answer = {'result': 'reset'};
      const row = 'claude/work@example.com/refill';
      final answer = await _press(quota, row, 'refill');
      expect(answer.outcome, SettingsPressOutcome.done);
      expect(answer.message, 'Refilled');
      expect(router.sent.single.url.path, '/quota/resets/redeem');
      expect((router.sent.single.body! as Map)['requestId'], _requestId);
      expect(
        _seen(container.read(quotaProvider)).where((r) => r.contains('Oct 22')),
        isEmpty,
      );
      // Another confirmation finds nothing to spend.
      expect(
        (await _press(quota, row, 'refill', requestId: _otherId)).outcome,
        SettingsPressOutcome.refused,
      );
      expect(router.sent, hasLength(1));
    });

    test('tried again goes out as it was, whatever changed since', () async {
      final (quota, router, _) = await online();
      router
        ..status = 502
        ..answer = {'result': 'unknown'};
      const row = 'claude/work@example.com/refill';
      final first = await _press(quota, row, 'refill');
      expect(first.outcome, SettingsPressOutcome.uncertain);
      expect(
        first.message,
        "No clear answer. Trying again won't use a second refill.",
      );

      // The refill was spent after all: the next reading has none.
      router.now = reading(updatedAt: '2026-10-09T04:46:00Z');
      await quota.refresh();
      router
        ..status = 200
        ..answer = {'result': 'reset', 'replayed': true};
      final again = await _press(quota, row, 'refill');
      expect(again.outcome, SettingsPressOutcome.done);
      expect(router.sent, hasLength(2));
      expect(router.sent.first.body, router.sent.last.body);
      // The same id never spends for another account.
      expect(
        (await _press(
          quota,
          'codex/team@example.com/refill',
          'refill',
        )).outcome,
        SettingsPressOutcome.refused,
      );
      expect(router.sent, hasLength(2));
    });
  });

  testWidgets('the router is read every two minutes while watched', (
    tester,
  ) async {
    final router = _Router();
    var clock = now;
    final container = _container(router, clock: () => clock);
    Future<void> pass(Duration time) async {
      clock = clock.add(time);
      await tester.pump(time);
    }

    await pass(const Duration(minutes: 5));
    expect(router.reads, 0);

    var watch = container.listen(quotaPollProvider, (_, _) {});
    await pass(const Duration(seconds: 1));
    expect(router.reads, 1);
    expect(container.read(quotaProvider).link, QuotaLink.online);
    await pass(const Duration(minutes: 2));
    expect(router.reads, 2);
    watch.close();
    await tester.pump();
    await pass(const Duration(minutes: 10));
    expect(router.reads, 2);

    // Opened again: an old reading is read anew, a fresh one is not.
    watch = container.listen(quotaPollProvider, (_, _) {});
    await pass(const Duration(seconds: 1));
    expect(router.reads, 3);
    watch.close();
    await tester.pump();
    watch = container.listen(quotaPollProvider, (_, _) {});
    await pass(const Duration(seconds: 1));
    expect(router.reads, 3);

    router.reachable = false;
    await pass(const Duration(minutes: 2));
    final offline = container.read(quotaProvider);
    expect(offline.link, QuotaLink.offline);
    expect(offline.reading, isNotNull);
    watch.close();
    await tester.pump();
  });

  testWidgets('the page reads the router only while Settings shows it', (
    tester,
  ) async {
    final router = _Router();
    final bridge = _Bridge();
    addTearDown(bridge.events.close);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: _container(router, bridge: bridge),
        child: const ShellSettingsPagesBinding(
          pages: [QuotaSettingsPage()],
          child: SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump(const Duration(minutes: 10));
    expect(router.reads, 0);
    expect(bridge.published, contains('Reading quota'));
    expect(bridge.published, isNot(contains('denial_quota.routerUrl')));

    bridge.events.add(const DenialPluginPagesRead());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(router.reads, 1);
    expect(bridge.published, contains('Now on work'));
    expect(bridge.published, isNot(contains('denial_quota.routerUrl')));

    // Settings went away: twelve seconds later nobody reads any more.
    await tester.pump(const Duration(seconds: 13));
    await tester.pump(const Duration(minutes: 10));
    expect(router.reads, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the page offers the router URL while it cannot reach it', (
    tester,
  ) async {
    final router = _Router()..reachable = false;
    final bridge = _Bridge();
    addTearDown(bridge.events.close);
    final container = _container(router, bridge: bridge);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ShellSettingsPagesBinding(
          pages: [QuotaSettingsPage()],
          child: SizedBox.shrink(),
        ),
      ),
    );
    final quota = container.read(quotaProvider.notifier);
    await quota.refresh();
    await tester.pump();
    expect(bridge.published, contains('denial_quota.routerUrl'));
    router.reachable = true;
    await quota.refresh();
    await tester.pump();
    expect(bridge.published, contains('Now on work'));
    expect(bridge.published, isNot(contains('denial_quota.routerUrl')));
    router.reachable = false;
    await quota.refresh();
    await tester.pump();
    expect(bridge.published, contains('Offline, last read just now'));
    expect(bridge.published, contains('denial_quota.routerUrl'));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('without an address the page asks for it and reads nothing', (
    tester,
  ) async {
    final router = _Router();
    final bridge = _Bridge();
    addTearDown(bridge.events.close);
    // The option as it is before anyone sets it.
    expect(routerAddressOption.initial, isEmpty);
    final container = ProviderContainer(
      overrides: [
        denialBridgeProvider.overrideWithValue(bridge),
        routerAddressProvider.overrideWithValue(
          parseRouterAddress(routerAddressOption.initial),
        ),
        routerTransportProvider.overrideWithValue(router.call),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ShellSettingsPagesBinding(
          pages: [QuotaSettingsPage()],
          child: SizedBox.shrink(),
        ),
      ),
    );
    final tile = container.listen(quotaPollProvider, (_, _) {});
    for (var read = 0; read < 60; read++) {
      bridge.events.add(const DenialPluginPagesRead());
      await tester.pump(const Duration(seconds: 5));
    }
    final page = (jsonDecode(bridge.published) as List).single as Map;
    expect(
      [
        for (final row in page['rows'] as List)
          ((row as Map)['kind'], row['text'] ?? row['label'], row['initial']),
      ],
      [('notice', 'Set the router address', null), ('text', 'Router URL', '')],
    );
    expect(router.reads, 0);
    expect(router.sent, isEmpty);
    final shown = quotaTileState(container.read(quotaProvider), words);
    expect((shown.title, shown.subtitle), ('Quota', 'Set the router address'));
    expect(shown.active, isFalse);
    tile.close();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 13));
  });

  testWidgets('an answer about the router URL comes with its row', (
    tester,
  ) async {
    final router = _Router()..status = 502;
    final bridge = _Bridge();
    addTearDown(bridge.events.close);
    final container = ProviderContainer(
      overrides: [
        denialBridgeProvider.overrideWithValue(bridge),
        routerAddressProvider.overrideWith(
          (ref) => parseRouterAddress(ref.watch(_typed)),
        ),
        routerTransportProvider.overrideWithValue(router.call),
        quotaClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ShellSettingsPagesBinding(
          pages: [QuotaSettingsPage()],
          child: SizedBox.shrink(),
        ),
      ),
    );
    final quota = container.read(quotaProvider.notifier);
    await quota.refresh();
    await tester.pump();
    // A refill without a clear answer, tried again once the address is bad.
    const row = 'claude/work@example.com/refill';
    await _press(quota, row, 'refill');
    // The reading that follows a press.
    await tester.pump(const Duration(milliseconds: 1));
    expect(bridge.published, isNot(contains('denial_quota.routerUrl')));
    container.read(_typed.notifier).type('nowhere');
    final answer = await _press(quota, row, 'refill');
    expect(answer.outcome, SettingsPressOutcome.refused);
    expect(answer.message, 'Check the router URL.');
    await tester.pump();
    expect(bridge.published, contains('denial_quota.routerUrl'));
    expect(router.sent, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('a router URL is http or https with a host', () {
    expect(parseRouterAddress(''), const RouterUnset());
    expect(parseRouterAddress('  '), const RouterUnset());
    expect(
      parseRouterAddress(' http://10.0.0.2:8318/quota?x=1#y '),
      RouterAt(Uri.parse('http://10.0.0.2:8318/quota')),
    );
    for (final typed in ['ftp://a/quota', 'quota', 'https://']) {
      expect(parseRouterAddress(typed), const RouterInvalid(), reason: typed);
    }
  });
}
