// Where recents puts the card, its name and the load, under each theme, as
// AppDeckLayer draws them on asama's screen.
import 'package:denial_desktop/src/widgets/overview/recents_load_strip.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/recents_deck_scene.dart';

/// ReferenceShellMetrics.statusBarHeight, and recentsStripTokens' small
/// space and touch unit.
const _statusBar = 48.0;
const _s = 11.0;
const _m = 22.0;

/// OverviewCardLabel: its height and its gap above the card.
const _label = 48.0 + 12.0;

void main() {
  for (final (side, screen) in [
    ('upright', recentsUpright),
    ('turned', recentsTurned),
  ]) {
    testWidgets('the strip, $side: the name clears the status bar, '
        'the strip sits the small space under the card', (tester) async {
      final deck = await pumpRecentsDeck(
        tester,
        theme: recentsStripTokens,
        screen: screen,
      );
      final card = deck.geometry.card;
      expect(card.top - _label, greaterThanOrEqualTo(_statusBar + _s - 0.01));
      final strip = tester.getRect(find.byType(RecentsLoadStrip));
      expect(strip.top, moreOrLessEquals(card.bottom + _s, epsilon: 0.5));
      expect(strip.bottom, lessThanOrEqualTo(screen.height - _m + 0.5));
      expect(strip.center.dx, moreOrLessEquals(screen.width / 2, epsilon: 1));
    });

    testWidgets("Denial, $side: the card is upstream's", (tester) async {
      final deck = await pumpRecentsDeck(
        tester,
        theme: ShellDesignTokens.denial,
        screen: screen,
      );
      final card = deck.geometry.card;
      expect(card.center, screen.center(Offset.zero));
      expect(card.height, moreOrLessEquals(screen.height * 0.63, epsilon: 1));
      expect(find.byType(RecentsLoadStrip), findsNothing);
    });
  }

  testWidgets('the strip, turned: the card shrinks to fit', (tester) async {
    final deck = await pumpRecentsDeck(
      tester,
      theme: recentsStripTokens,
      screen: recentsTurned,
    );
    final card = deck.geometry.card;
    // Its name the small space under the status bar.
    expect(card.top, moreOrLessEquals(_statusBar + _s + _label, epsilon: 0.01));
    expect(card.height, lessThan(540 * 0.63));
  });
}
