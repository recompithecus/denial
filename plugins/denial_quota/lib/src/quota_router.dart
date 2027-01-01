/// The quota router's HTTP contract: cliproxyapi-nix, docs/quota-router.md.
/// The router owns the credentials; this plugin names only accounts. The
/// rules came from Forgerie's account meters (`accountOverride.ts`,
/// `redeemReset.ts`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'quota_reading.dart';

/// The origin the router allows for this plugin.
const quotaOrigin = 'denial://quota';

/// A request as it goes out. [body] is JSON.
typedef RouterRequest = ({
  String method,
  Uri url,
  Map<String, String> headers,
  Object? body,
  Duration timeout,
});

/// The router's answer. [body] is null when it is not JSON.
typedef RouterResponse = ({int status, Object? body});

/// Sends one request, or throws when there is no answer.
typedef RouterTransport = Future<RouterResponse> Function(
  RouterRequest request,
);

/// Why a pin did not change. The router's own words are for its log; the page
/// has its own for each of these.
enum PinRefusal {
  invalidRequest('invalid_request'),
  confirmationRequired('confirmation_required'),
  originRejected('origin_rejected'),
  accountNotFound('account_not_found'),
  ambiguousAccount('ambiguous_account'),

  /// The router's last reading shows no quota for the account that was
  /// chosen, whatever the others have.
  unavailable('unavailable'),
  unsupportedProvider('unsupported_provider'),

  /// Nothing was sent: there is no address.
  noAddress(null);

  const PinRefusal(this.wire);

  final String? wire;
}

/// Why no refill was spent.
enum RefillRefusal {
  invalidRequest('invalid_request'),
  confirmationRequired('confirmation_required'),
  originRejected('origin_rejected'),
  accountNotFound('account_not_found'),
  ambiguousAccount('ambiguous_account'),
  unavailable('unavailable'),

  /// The service takes one only near a limit.
  notLimited('not_limited'),
  cooldown('cooldown'),
  ineligible('ineligible'),

  /// The id belongs to another confirmation.
  requestConflict('request_conflict'),

  /// An earlier refill of the account has no known outcome, and the router
  /// takes no other until it has. It sent nothing for this one.
  earlierPending('pending'),

  /// The service did not take the account's login.
  loginRejected('upstream_auth_error'),

  /// Nothing was sent: there is no address.
  noAddress(null);

  const RefillRefusal(this.wire);

  final String? wire;
}

/// What became of a change of a pin.
sealed class PinOutcome {
  const PinOutcome();
}

final class PinHeld extends PinOutcome {
  const PinHeld(this.pin, {required this.applied});

  final QuotaPin pin;
  final bool applied;
}

/// Also when there was none.
final class PinGone extends PinOutcome {
  const PinGone();
}

final class PinRefused extends PinOutcome {
  const PinRefused(this.why);

  final PinRefusal why;
}

/// Nobody can say. The next reading shows it.
final class PinUncertain extends PinOutcome {
  const PinUncertain();
}

/// What became of a refill.
sealed class RefillOutcome {
  const RefillOutcome();
}

/// It is gone: spent now, or [already] by an earlier request.
final class RefillSpent extends RefillOutcome {
  const RefillSpent({this.already = false});

  final bool already;
}

final class RefillRefused extends RefillOutcome {
  const RefillRefused(this.why);

  final RefillRefusal why;
}

/// Nobody can say. The same request id asks again and spends nothing more.
final class RefillUncertain extends RefillOutcome {
  const RefillUncertain();
}

final class QuotaRouter {
  const QuotaRouter(this.address, {this.transport = sendOverHttp});

  /// Where the reading is: `https://…/quota`.
  final Uri address;
  final RouterTransport transport;

  static const _readTimeout = Duration(seconds: 15);
  static const _pinTimeout = Duration(seconds: 25);

  /// Under the minute that Settings waits, so that it hears "uncertain".
  static const _refillTimeout = Duration(seconds: 50);

  Future<QuotaReading> read() async {
    final answer = await transport((
      method: 'GET',
      url: address,
      headers: const {'Accept': 'application/json'},
      body: null,
      timeout: _readTimeout,
    ));
    if (answer.status != HttpStatus.ok) {
      throw HttpException('status ${answer.status}', uri: address);
    }
    return QuotaReading.fromJson(answer.body);
  }

  Future<PinOutcome> pin(String group, String email, PinMode mode) async {
    final answer = await _change('PUT', {
      'provider': group,
      'email': email,
      'mode': mode.wire,
    });
    final body = answer?.body;
    if (answer?.status == HttpStatus.ok &&
        body is Map &&
        body['result'] == 'set' &&
        body['provider'] == group &&
        body['mode'] == mode.wire) {
      final pin = QuotaPin.tryRead(body);
      final applied = body['applied'];
      if (pin != null &&
          pin.email.toLowerCase() == email.toLowerCase() &&
          applied is bool) {
        return PinHeld(pin, applied: applied);
      }
    }
    return _pinFailure(answer);
  }

  Future<PinOutcome> unpin(String group) async {
    final answer = await _change('DELETE', {'provider': group});
    final body = answer?.body;
    if (answer?.status == HttpStatus.ok &&
        body is Map &&
        const {'cleared', 'none'}.contains(body['result']) &&
        body['provider'] == group) {
      return const PinGone();
    }
    return _pinFailure(answer);
  }

  Future<RouterResponse?> _change(String method, Map<String, String> body) =>
      _write((
        method: method,
        url: _beside('override'),
        headers: const {'X-Quota-Override-Confirmation': 'use-this-account'},
        body: body,
        timeout: _pinTimeout,
      ));

  PinOutcome _pinFailure(RouterResponse? answer) {
    final result = _refusal(answer);
    final why = PinRefusal.values
        .where((why) => why.wire != null && why.wire == result)
        .firstOrNull;
    return why == null ? const PinUncertain() : PinRefused(why);
  }

  /// Spends one refill of the account. [requestId] is a lowercase UUID v4
  /// made once for a confirmation; sending it again, with the same account,
  /// gets the recorded answer.
  Future<RefillOutcome> refill({
    required String group,
    required String email,
    required bool restarts,
    required String requestId,
  }) async {
    final answer = await _write((
      method: 'POST',
      url: _beside('resets/redeem'),
      headers: const {'X-Quota-Reset-Confirmation': 'use-one-reset'},
      body: {
        'provider': group,
        'email': email,
        'requestId': requestId,
        'confirm': true,
        'clockPolicy': restarts ? 'restart' : 'preserve',
      },
      timeout: _refillTimeout,
    ));
    final body = answer?.body;
    if (answer?.status == HttpStatus.ok && body is Map) {
      if (body['result'] == 'reset') return const RefillSpent();
      if (body['result'] == 'already_used') {
        return const RefillSpent(already: true);
      }
    }
    return _refillFailure(answer);
  }

  RefillOutcome _refillFailure(RouterResponse? answer) {
    final body = answer?.body;
    // The one refusal the router gives as a failure of the service.
    final result =
        answer?.status == HttpStatus.badGateway &&
            body is Map &&
            body['result'] == RefillRefusal.loginRejected.wire
        ? RefillRefusal.loginRejected.wire
        : _refusal(answer);
    final why = RefillRefusal.values
        .where((why) => why.wire != null && why.wire == result)
        .firstOrNull;
    // "Pending" is about an earlier request unless the router replays this
    // one: then it was sent, and nobody knows what became of it.
    final unclear =
        why == RefillRefusal.earlierPending &&
        (body is! Map || body['replayed'] != false);
    return why == null || unclear
        ? const RefillUncertain()
        : RefillRefused(why);
  }

  /// `…/quota` with [path] after it.
  Uri _beside(String path) => address.replace(
    path: '${address.path.replaceFirst(RegExp(r'/+$'), '')}/$path',
  );

  /// Null without an answer: the router may have had the request.
  Future<RouterResponse?> _write(RouterRequest request) async {
    try {
      return await transport((
        method: request.method,
        url: request.url,
        headers: {
          'Content-Type': 'application/json',
          'Origin': quotaOrigin,
          ...request.headers,
        },
        body: request.body,
        timeout: request.timeout,
      ));
    } on Exception {
      return null;
    }
  }

  /// The code of an answer that says nothing was done.
  static String? _refusal(RouterResponse? answer) {
    final body = answer?.body;
    if (answer == null || answer.status < 400 || answer.status >= 500) {
      return null;
    }
    return switch (body) {
      {'result': final String result} => result,
      _ => null,
    };
  }
}

/// More than any answer of the router.
const _maximumBytes = 1024 * 1024;

Future<RouterResponse> sendOverHttp(RouterRequest request) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    return await _exchange(client, request).timeout(request.timeout);
  } finally {
    client.close(force: true);
  }
}

Future<RouterResponse> _exchange(
  HttpClient client,
  RouterRequest request,
) async {
  final out = await client.openUrl(request.method, request.url);
  // A change goes to the address it was meant for, or nowhere.
  out.followRedirects = false;
  request.headers.forEach(out.headers.set);
  if (request.body case final body?) {
    final bytes = utf8.encode(jsonEncode(body));
    out.contentLength = bytes.length;
    out.add(bytes);
  }
  final answer = await out.close();
  final bytes = <int>[];
  await for (final chunk in answer) {
    bytes.addAll(chunk);
    if (bytes.length > _maximumBytes) {
      throw HttpException('answer too long', uri: request.url);
    }
  }
  Object? body;
  try {
    body = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    body = null;
  }
  return (status: answer.statusCode, body: body);
}
