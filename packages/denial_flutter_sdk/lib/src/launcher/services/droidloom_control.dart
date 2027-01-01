import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// droidloomd's control socket: one JSON request, one JSON answer, then
/// the connection closes.
class DroidloomControl {
  const DroidloomControl({this.socket = '/run/droidloom/control.sock'});

  final String socket;

  /// Sends [request] and returns the answer, or why there is none.
  Future<DroidloomAnswer> request(
    Map<String, Object?> request, {
    required Duration timeout,
  }) async {
    Socket? connection;
    try {
      connection = await Socket.connect(
        InternetAddress(socket, type: InternetAddressType.unix),
        0,
      ).timeout(timeout);
      connection.write(jsonEncode(request));
      final reply = utf8.decoder.bind(connection).join();
      // The answer comes once the request is complete.
      unawaited(connection.close());
      final answer = jsonDecode((await reply.timeout(timeout)).trim());
      if (answer is! Map<String, Object?>) {
        return const DroidloomFailed('Droidloom did not answer');
      }
      if (answer['ok'] == true) return DroidloomDone(answer);
      final message = answer['message'];
      return DroidloomFailed(
        message is String ? message : 'Droidloom did not answer',
      );
    } on SocketException {
      return const DroidloomFailed('Droidloom does not run');
    } on TimeoutException {
      return const DroidloomFailed('Droidloom did not answer');
    } on FormatException {
      return const DroidloomFailed('Droidloom did not answer');
    } finally {
      connection?.destroy();
    }
  }
}

sealed class DroidloomAnswer {
  const DroidloomAnswer();
}

/// The request succeeded; [fields] is the whole answer.
final class DroidloomDone extends DroidloomAnswer {
  const DroidloomDone(this.fields);

  final Map<String, Object?> fields;
}

final class DroidloomFailed extends DroidloomAnswer {
  const DroidloomFailed(this.reason);

  final String reason;
}
