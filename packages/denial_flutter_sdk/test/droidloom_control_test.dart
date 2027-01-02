import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/src/launcher/services/droidloom_control.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A control socket that answers each request with [answer], after
/// recording it.
Future<(ServerSocket, List<Map<String, Object?>>)> serve(
  String path,
  String? Function(Map<String, Object?> request) answer,
) async {
  final server = await ServerSocket.bind(
    InternetAddress(path, type: InternetAddressType.unix),
    0,
  );
  final requests = <Map<String, Object?>>[];
  server.listen((client) async {
    final text = await utf8.decoder.bind(client).join();
    final request = jsonDecode(text) as Map<String, Object?>;
    requests.add(request);
    final reply = answer(request);
    if (reply != null) client.write(reply);
    await client.close();
  });
  return (server, requests);
}

void main() {
  late Directory root;
  late String socket;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('denial-droidloom-');
    socket = p.join(root.path, 'control.sock');
  });

  tearDown(() => root.delete(recursive: true));

  test('one request, its whole answer', () async {
    final (server, requests) = await serve(
      socket,
      (_) => '{"ok":true,"message":"read x","application":{"system":false}}',
    );
    addTearDown(server.close);
    final answer = await DroidloomControl(socket: socket).request({
      'command': 'application_details',
      'package': 'x',
      'user': 0,
    }, timeout: const Duration(seconds: 5));
    expect(requests.single['command'], 'application_details');
    expect(answer, isA<DroidloomDone>());
    expect(
      ((answer as DroidloomDone).fields['application']! as Map)['system'],
      false,
    );
  });

  test("a refusal carries Droidloom's message", () async {
    final (server, _) = await serve(
      socket,
      (_) => '{"ok":false,"message":"System apps cannot be removed"}',
    );
    addTearDown(server.close);
    final answer = await DroidloomControl(socket: socket)
        .request({'command': 'x'}, timeout: const Duration(seconds: 5));
    expect((answer as DroidloomFailed).reason, 'System apps cannot be removed');
  });

  test('no socket and no answer are failures', () async {
    final none = await DroidloomControl(socket: socket)
        .request({'command': 'x'}, timeout: const Duration(seconds: 5));
    expect((none as DroidloomFailed).reason, 'Droidloom does not run');

    final (server, _) = await serve(socket, (_) => null);
    addTearDown(server.close);
    final empty = await DroidloomControl(socket: socket)
        .request({'command': 'x'}, timeout: const Duration(seconds: 5));
    expect((empty as DroidloomFailed).reason, 'Droidloom did not answer');
  });
}
