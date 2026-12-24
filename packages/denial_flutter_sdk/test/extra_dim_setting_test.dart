import 'package:denial_flutter_sdk/src/settings/shell_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extra dim is off by default and survives a save', () {
    final settings = ShellSettings.fromJson(<String, dynamic>{});
    expect(settings.appearance.extraDim, isFalse);
    expect(
      ShellSettings.fromJson(<String, dynamic>{
        'appearance': <String, dynamic>{'extraDim': 'on'},
      }).appearance.extraDim,
      isFalse,
    );

    final on = settings.copyWith(
      appearance: settings.appearance.copyWith(extraDim: true),
    );
    expect(on, isNot(settings));
    expect(on.appearance.hashCode, isNot(settings.appearance.hashCode));
    final appearance = on.toJson()['appearance'] as Map<String, Object?>;
    expect(appearance['extraDim'], isTrue);
    expect(on.differenceFrom(settings), <String, Object?>{
      'appearance': <String, Object?>{'extraDim': true},
    });
    expect(
      ShellSettings.fromJson(<String, dynamic>{
        'appearance': <String, dynamic>{'extraDim': true},
      }).appearance.extraDim,
      isTrue,
    );

    // Saving another appearance setting keeps the user's choice.
    final later = on.copyWith(
      appearance: on.appearance.copyWith(liquidAnimations: false),
    );
    expect(later.appearance.extraDim, isTrue);
    expect(later.differenceFrom(on), <String, Object?>{
      'appearance': <String, Object?>{'liquidAnimations': false},
    });
  });
}
