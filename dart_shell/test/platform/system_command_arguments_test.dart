import 'package:denial_flutter_sdk/platform.dart' show SystemCommandArguments;
import 'package:test/test.dart';

void main() {
  test('deniald takes 1 to 4,096 bytes per argument, no NUL, 64 at most', () {
    expect(
      SystemCommandArguments.accepted(const ['/bin/sh', '-c', 'x']),
      isTrue,
    );
    expect(SystemCommandArguments.accepted(const []), isTrue);
    for (final argv in [
      const ['/bin/sh', ''],
      const ['a\u0000b'],
      ['x' * 4097],
      List.filled(65, 'x'),
      List.filled(17, 'x' * 4000),
    ]) {
      expect(SystemCommandArguments.accepted(argv), isFalse);
    }
    expect(SystemCommandArguments.accepted(['x' * 4096]), isTrue);
  });
}
