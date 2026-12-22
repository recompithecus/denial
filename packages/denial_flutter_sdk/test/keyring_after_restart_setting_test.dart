import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('asking for the keyring after a restart is on by default', () {
    final defaults = ShellSettings.fromJson(<String, dynamic>{});
    expect(defaults.lockScreen.keyringAfterRestart, isTrue);
    final lockJson = defaults.toJson()['lockScreen'] as Map<String, Object?>;
    expect(lockJson['keyringAfterRestart'], isTrue);
  });

  test('turning it off survives a save, and only it differs', () {
    final defaults = ShellSettings.fromJson(<String, dynamic>{});
    final off = defaults.copyWith(
      lockScreen: defaults.lockScreen.copyWith(keyringAfterRestart: false),
    );
    expect(
      ShellSettings.fromJson(off.toJson()).lockScreen.keyringAfterRestart,
      isFalse,
    );
    expect(off.differenceFrom(defaults), <String, Object?>{
      'lockScreen': <String, Object?>{'keyringAfterRestart': false},
    });
    expect(off, isNot(defaults));
  });

  test('a value of the wrong type is not an instruction', () {
    final settings = ShellSettings.fromJson(<String, dynamic>{
      'lockScreen': <String, dynamic>{'keyringAfterRestart': 'no'},
    });
    expect(settings.lockScreen.keyringAfterRestart, isTrue);
  });
}
