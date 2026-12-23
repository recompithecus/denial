import 'dart:ui';

import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/state/system_overlay_hints.dart';
import 'package:test/test.dart';

void main() {
  group('System overlay hints', () {
    test('a namespace without hints is a card as before', () {
      final hints = SystemOverlayHints.of('dev.denial.Polkit');
      expect(hints.id, 'dev.denial.Polkit');
      expect(hints.ownEntrance, isFalse);
      expect(hints.fillsScreen, isFalse);
    });

    test('hints follow the id, each after a semicolon', () {
      final hints = SystemOverlayHints.of(
        'dev.denial.FileChooser;own-entrance;fills-screen;later-hint',
      );
      expect(hints.id, 'dev.denial.FileChooser');
      expect(hints.ownEntrance, isTrue);
      expect(hints.fillsScreen, isTrue);
    });

    test('an overlay that fills the screen reaches its top', () {
      const view = Size(400, 900);
      const surface = Size(400, 900);
      final card = ReferenceShellMetrics.systemOverlayRect(
        view,
        surface,
        0,
        shortcuts: false,
        shape: (split: true, height: 1.0),
      );
      final filling = ReferenceShellMetrics.systemOverlayRect(
        view,
        surface,
        0,
        shortcuts: false,
        shape: (split: true, height: 1.0),
        fillsScreen: true,
      );
      expect(card.top, ReferenceShellMetrics.statusBarHeight);
      expect(filling, const Rect.fromLTWH(0, 0, 400, 900));
    });
  });
}
