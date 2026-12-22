// A theme that puts the lock glyph in the status row and sets the centred
// face keeps the glyph off every line of text on the phone's lock, upright
// and turned, in every clock style. Denial's own look keeps its glyph under
// the status row, where a turned phone's classic date reaches it.
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'support/surface_scenes.dart';

/// The centred face as a theme would set it: the glyph in the status row,
/// the date and time from fixed steps, the turned face split in halves.
const centredTokens = ShellDesignTokens(
  id: 'centred-face-test',
  lock: ShellLockTokens(
    glyphPlacement: ShellLockGlyphPlacement.statusRow,
    glyph: 22,
    centredFace: ShellLockCentredFace(
      dateTop: 176,
      dateGap: 11,
      notesGap: 66,
      margin: 44,
      turnedNotesTop: 22,
    ),
    dateFromRole: true,
    faceScrim: 0.28,
    statusInFaceInk: true,
    notesOverrun: 88,
    notesFade: 44,
  ),
);

/// Every line of text on the screen but the glyph itself.
List<(String, Rect)> textRects(WidgetTester tester) {
  final glyph = String.fromCharCode(Icons.lock_rounded.codePoint);
  return [
    for (final element in find.byType(RichText).evaluate())
      if (element.renderObject case final RenderParagraph paragraph
          when paragraph.hasSize &&
              paragraph.size.width > 0 &&
              paragraph.text.toPlainText().trim().isNotEmpty &&
              paragraph.text.toPlainText() != glyph)
        (
          paragraph.text.toPlainText(),
          MatrixUtils.transformRect(
            paragraph.getTransformTo(null),
            Offset.zero & paragraph.size,
          ),
        ),
  ];
}

void main() {
  for (final style in LockClockStyle.values) {
    for (final (side, size) in [
      ('upright', surfacePortrait),
      ('turned', surfaceLandscape),
    ]) {
      testWidgets('the glyph clears every line, ${style.name}, $side', (
        tester,
      ) async {
        await pumpSurface(tester, lockNotesScene(style), size, centredTokens);
        final glyph = tester.getRect(find.byIcon(Icons.lock_rounded));
        expect(glyph.height, 22);
        final lines = textRects(tester);
        expect(lines, isNotEmpty);
        for (final (text, rect) in lines) {
          expect(
            glyph.overlaps(rect),
            isFalse,
            reason: 'the glyph $glyph overlaps "$text" at $rect',
          );
        }
        await settleSurface(tester);
      });
    }
  }

  testWidgets(
    'the centred date sits 176 down, centred, the glyph in the status row',
    (tester) async {
      await pumpSurface(
        tester,
        lockNotesScene(LockClockStyle.classic),
        surfacePortrait,
        centredTokens,
      );
      final glyph = tester.getRect(find.byIcon(Icons.lock_rounded));
      // In the status row: its middle on the row's middle.
      expect(glyph.center.dy, closeTo(22 + 15 / 2, 0.01));
      final dates = [
        for (final (text, rect) in textRects(tester))
          if (text.contains('December')) rect,
      ];
      expect(dates, isNotEmpty);
      for (final date in dates) {
        expect(date.top, closeTo(176, 0.01));
        expect(date.center.dx, closeTo(surfacePortrait.width / 2, 0.5));
      }
      await settleSurface(tester);
    },
  );
}
