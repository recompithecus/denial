import 'package:denial_flutter_sdk/src/settings/shell_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gesture hints default on and survive a save', () {
    final settings = ShellSettings.fromJson(<String, dynamic>{});
    expect(settings.appearance.gestureHint, isTrue);
    expect(
      ShellSettings.fromJson(<String, dynamic>{
        'appearance': <String, dynamic>{'gestureHint': 'off'},
      }).appearance.gestureHint,
      isTrue,
    );

    final off = settings.copyWith(
      appearance: settings.appearance.copyWith(gestureHint: false),
    );
    expect(off, isNot(settings));
    expect(off.appearance.hashCode, isNot(settings.appearance.hashCode));
    final appearance = off.toJson()['appearance'] as Map<String, Object?>;
    expect(appearance['gestureHint'], isFalse);
    expect(off.differenceFrom(settings), <String, Object?>{
      'appearance': <String, Object?>{'gestureHint': false},
    });
    final loaded = ShellSettings.fromJson(<String, dynamic>{
      'appearance': <String, dynamic>{'gestureHint': false},
    });
    expect(loaded.appearance.gestureHint, isFalse);

    // Saving another appearance setting keeps the user's choice.
    final later = off.copyWith(
      appearance: off.appearance.copyWith(liquidAnimations: false),
    );
    expect(later.appearance.gestureHint, isFalse);
    expect(later.differenceFrom(off), <String, Object?>{
      'appearance': <String, Object?>{'liquidAnimations': false},
    });
  });
}
