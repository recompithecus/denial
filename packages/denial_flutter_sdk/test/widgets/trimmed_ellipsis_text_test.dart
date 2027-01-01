import 'package:denial_flutter_sdk/controls.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('trimEllipsisText strips trailing whitespace before the ellipsis', () {
    // At maxLength 7, "blabla " + "…" would be 8 chars; "blabla…" is 7 chars.
    expect(
      trimEllipsisText('blabla more text', (s) => s.length <= 7),
      'blabla…',
    );
    // Even with maxLength 8 (where "blabla …" would fit), trailing space is stripped.
    expect(
      trimEllipsisText('blabla   more text', (s) => s.length <= 8),
      'blabla…',
    );
    expect(
      trimEllipsisText('first line\nsecond line', (s) => s.length <= 12),
      'first line…',
    );
  });

  test('trimEllipsisText returns text unchanged when it fits', () {
    expect(trimEllipsisText('short', (s) => s.length <= 10), 'short');
    expect(trimEllipsisText('', (s) => true), '');
  });

  test('trimEllipsisText keeps multi-codepoint emoji clusters intact', () {
    const family = '👨‍👩‍👧‍👦';
    const text = 'hi $family there';
    // Allow "hi " + family + "…", but not the next word.
    final withFamily = 'hi $family…';
    expect(
      trimEllipsisText(text, (s) => s.length <= withFamily.length),
      withFamily,
    );
    // Allow fewer code units than "hi " + family + "…": must drop the entire
    // emoji cluster and strip the preceding space rather than splitting it.
    expect(
      trimEllipsisText(text, (s) => s.length <= withFamily.length - 1),
      'hi…',
    );
  });

  test('trimEllipsisText returns null when even ellipsis does not fit', () {
    expect(trimEllipsisText('hello', (s) => false), isNull);
  });

  testWidgets('it is set in the face around it', (tester) async {
    for (final width in [400.0, 60.0]) {
      for (final lines in [1, null]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: DefaultTextStyle(
              style: const TextStyle(fontFamily: 'Face'),
              child: Center(
                child: SizedBox(
                  width: width,
                  child: TrimmedEllipsisText(
                    'A title of some length',
                    maxLines: lines,
                    // Fallback fonts and no family, as every shell style.
                    style: ShellText.base,
                  ),
                ),
              ),
            ),
          ),
        );
        final text = tester.widget<RichText>(find.byType(RichText)).text;
        // What the engine is given: a style with fallbacks sets the family
        // too, so each one down to the words has to name it.
        text.visitChildren((span) {
          final style = span.style;
          if (style?.fontFamilyFallback != null) {
            expect(style!.fontFamily, 'Face', reason: '$width, $lines');
          }
          return true;
        });
      }
    }
  });
}
