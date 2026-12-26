import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_quota/src/quota_reading.dart';
import 'package:denial_quota/src/quota_router.dart';
import 'package:test/test.dart';

import 'support/readings.dart';

// Everything here goes over HTTP to a server of the test's own on the
// loopback device. Nothing may ever reach a real router.

const _requestId = '0b8c7d0e-6a1f-4c2b-9d3e-1f2a3b4c5d6e';

typedef _Seen = ({
  String method,
  String path,
  Map<String, String?> headers,
  String body,
});

class _Server {
  _Server._(this._http) {
    _http.listen((request) async {
      seen.add((
        method: request.method,
        path: request.uri.toString(),
        headers: {
          for (final name in const [
            'origin',
            'content-type',
            'x-quota-override-confirmation',
            'x-quota-reset-confirmation',
          ])
            name: request.headers.value(name),
        },
        body: await utf8.decodeStream(request),
      ));
      request.response.statusCode = status;
      location?.let((to) => request.response.headers.set('location', to));
      request.response.write(raw ?? jsonEncode(answer));
      await request.response.close();
    });
  }

  static Future<_Server> start() async {
    final server = _Server._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    // Its address outlives it, for the tests that stop it.
    server.router;
    return server;
  }

  final HttpServer _http;
  final seen = <_Seen>[];
  int status = 200;
  Object? answer;
  String? raw;
  String? location;

  late final router = QuotaRouter(
    Uri.parse('http://127.0.0.1:${_http.port}/quota'),
  );

  Future<void> stop() => _http.close(force: true);
}

extension on String {
  void let(void Function(String value) use) => use(this);
}

Map<String, Object?> _set({
  String mode = 'until_drained',
  String? expiresAt,
  String state = 'active',
  String? backAt,
}) => {
  'result': 'set',
  'provider': 'codex',
  'applied': true,
  ...pin(
    'spare@example.com',
    mode: mode,
    expiresAt: expiresAt,
    state: state,
    backAt: backAt,
  ),
};

void main() {
  late _Server server;
  setUp(() async => server = await _Server.start());
  tearDown(() => server.stop());

  Future<PinOutcome> pinSpare([PinMode mode = PinMode.untilDrained]) =>
      server.router.pin('codex', 'spare@example.com', mode);
  Future<RefillOutcome> refill() => server.router.refill(
    group: 'claude',
    email: 'work@example.com',
    restarts: false,
    requestId: _requestId,
  );

  group('reading', () {
    test('is a plain GET', () async {
      server.answer = reading();
      final read = await server.router.read();
      expect(read.group('claude')!.inUse!.email, 'work@example.com');
      final asked = server.seen.single;
      expect((asked.method, asked.path, asked.body), ('GET', '/quota', ''));
      expect(asked.headers.values.nonNulls, isEmpty);
    });

    test('fails on a bad status, a bad body and no answer', () async {
      server
        ..answer = reading()
        ..status = 503;
      await expectLater(server.router.read(), throwsException);
      server
        ..status = 200
        ..raw = '<html>';
      await expectLater(server.router.read(), throwsException);
      await server.stop();
      await expectLater(server.router.read(), throwsException);
    });
  });

  group('pinning', () {
    test('sends exactly what the contract names', () async {
      server.answer = _set();
      final outcome = await pinSpare() as PinHeld;
      expect(outcome.applied, isTrue);
      expect(outcome.pin.email, 'spare@example.com');
      expect(outcome.pin.mode, PinMode.untilDrained);
      final sent = server.seen.single;
      expect((sent.method, sent.path), ('PUT', '/quota/override'));
      expect(sent.headers, {
        'origin': 'denial://quota',
        'content-type': 'application/json',
        'x-quota-override-confirmation': 'use-this-account',
        'x-quota-reset-confirmation': null,
      });
      expect(jsonDecode(sent.body), {
        'provider': 'codex',
        'email': 'spare@example.com',
        'mode': 'until_drained',
      });
    });

    test('for 12 hours names that mode and has an end', () async {
      server.answer = _set(mode: 'hours12', expiresAt: '2026-10-09T16:45:00Z');
      final outcome = await pinSpare(PinMode.hours12) as PinHeld;
      expect(outcome.pin.expiresAt, DateTime.utc(2026, 10, 9, 16, 45));
      expect((jsonDecode(server.seen.single.body) as Map)['mode'], 'hours12');
    });

    test('a pin whose mode changes while it rests goes on resting', () async {
      server.answer = _set(
        mode: 'hours12',
        expiresAt: '2026-10-09T16:45:00Z',
        state: 'resting',
        backAt: '2026-10-09T07:40:00Z',
      );
      final timed = await pinSpare(PinMode.hours12) as PinHeld;
      expect(timed.pin.resting, isTrue);
      expect(timed.pin.backAt, DateTime.utc(2026, 10, 9, 7, 40));
      server.answer = _set(state: 'resting');
      final open = await pinSpare() as PinHeld;
      expect(open.pin.resting, isTrue);
      expect(open.pin.backAt, isNull);
    });

    test('is done only when the answer is about this request', () async {
      for (final answer in <Object?>[
        {..._set(), 'email': 'team@example.com'},
        {..._set(), 'provider': 'claude'},
        {..._set(), 'applied': null},
        {..._set(), 'mode': 'hours12', 'expiresAt': '2026-10-09T16:45:00Z'},
        {..._set()}..remove('mode'),
        {..._set(), 'setAt': 'now'},
        {'result': 'cleared', 'provider': 'codex', 'applied': true},
        'text',
        null,
      ]) {
        server.answer = answer;
        expect(await pinSpare(), isA<PinUncertain>(), reason: '$answer');
      }
    });

    test('is refused by each code of the contract', () async {
      for (final why in PinRefusal.values) {
        final code = why.wire;
        if (code == null) continue;
        server
          ..status = switch (why) {
            PinRefusal.invalidRequest || PinRefusal.confirmationRequired => 400,
            PinRefusal.originRejected => 403,
            _ => 409,
          }
          ..answer = {'result': code, 'message': 'For the log.'};
        expect((await pinSpare() as PinRefused).why, why);
      }
    });

    test('is uncertain when nothing clear comes back', () async {
      for (final (status, result) in const [
        (502, 'unknown'),
        (500, 'unavailable'),
        (409, 'something_new'),
      ]) {
        server
          ..status = status
          ..answer = {'result': result};
        expect(await pinSpare(), isA<PinUncertain>(), reason: result);
      }
      await server.stop();
      expect(await pinSpare(), isA<PinUncertain>());
    });

    test('a redirect is not followed', () async {
      server
        ..status = 307
        ..location = '/elsewhere'
        ..answer = _set();
      expect(await pinSpare(), isA<PinUncertain>());
      expect(server.seen, hasLength(1));
    });

    test('is cleared with a DELETE that names only the group', () async {
      for (final result in ['cleared', 'none']) {
        server.answer = {
          'result': result,
          'provider': 'codex',
          'applied': true,
        };
        expect(await server.router.unpin('codex'), isA<PinGone>());
      }
      final sent = server.seen.last;
      expect((sent.method, sent.path), ('DELETE', '/quota/override'));
      expect(jsonDecode(sent.body), {'provider': 'codex'});
      expect(sent.headers['x-quota-override-confirmation'], 'use-this-account');
      expect(sent.headers['origin'], 'denial://quota');
      server.answer = {'result': 'cleared', 'provider': 'claude'};
      expect(await server.router.unpin('codex'), isA<PinUncertain>());
    });
  });

  group('a refill', () {
    test('sends exactly what the contract names', () async {
      server.answer = {'result': 'reset', 'message': 'Refilled.'};
      expect((await refill() as RefillSpent).already, isFalse);
      final sent = server.seen.single;
      expect((sent.method, sent.path), ('POST', '/quota/resets/redeem'));
      expect(sent.headers, {
        'origin': 'denial://quota',
        'content-type': 'application/json',
        'x-quota-override-confirmation': null,
        'x-quota-reset-confirmation': 'use-one-reset',
      });
      expect(jsonDecode(sent.body), {
        'provider': 'claude',
        'email': 'work@example.com',
        'requestId': _requestId,
        'confirm': true,
        'clockPolicy': 'preserve',
      });
      await server.router.refill(
        group: 'codex',
        email: 'team@example.com',
        restarts: true,
        requestId: _requestId,
      );
      expect(
        (jsonDecode(server.seen.last.body) as Map)['clockPolicy'],
        'restart',
      );
    });

    test('is spent only on a 200 that says so', () async {
      server.answer = {'result': 'already_used'};
      expect((await refill() as RefillSpent).already, isTrue);
      for (final answer in <Object?>[
        {'result': 'pending'},
        {'result': 'unknown'},
        'text',
        null,
      ]) {
        server.answer = answer;
        expect(await refill(), isA<RefillUncertain>(), reason: '$answer');
      }
    });

    test('is refused by each code of the contract', () async {
      for (final why in RefillRefusal.values) {
        final code = why.wire;
        if (code == null) continue;
        server
          ..status = switch (why) {
            RefillRefusal.invalidRequest ||
            RefillRefusal.confirmationRequired => 400,
            RefillRefusal.originRejected => 403,
            RefillRefusal.loginRejected => 502,
            _ => 409,
          }
          ..answer = {
            'result': code,
            'message': 'For the log.',
            'replayed': false,
          };
        expect((await refill() as RefillRefused).why, why);
      }
    });

    test('that was sent and is still pending has no clear answer', () async {
      server
        ..status = 409
        ..answer = {'result': 'pending', 'replayed': true};
      expect(await refill(), isA<RefillUncertain>());
    });

    test('is never spent or refused when nobody can say', () async {
      for (final (status, result) in const [
        (409, 'pending'),
        (409, 'something_new'),
        (502, 'unknown'),
        (502, 'not_limited'),
      ]) {
        server
          ..status = status
          ..answer = {'result': result};
        expect(await refill(), isA<RefillUncertain>(), reason: result);
      }
      await server.stop();
      expect(await refill(), isA<RefillUncertain>());
    });
  });

  test('changes go beside the address, whatever its end', () async {
    final sent = <Uri>[];
    final router = QuotaRouter(
      Uri.parse('https://router.example/quota/'),
      transport: (request) async {
        sent.add(request.url);
        return (status: 502, body: null);
      },
    );
    await router.unpin('codex');
    expect(sent.single.toString(), 'https://router.example/quota/override');
  });

  test('no answer in time is uncertain', () async {
    final router = QuotaRouter(
      Uri.parse('https://router.example/quota'),
      transport: (request) => throw TimeoutException('late', request.timeout),
    );
    expect(await router.unpin('codex'), isA<PinUncertain>());
  });
}
