// The open shade's grown clock and its date stop before the header actions
// at every size, in both clock formats and every locale. The test face draws
// each glyph a full em wide, wider than any real face, so it is a worst case.
import 'package:denial_desktop/src/widgets/shade/quick_settings_panel.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_desktop/src/widgets/shade/shade_reference_geometry.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Wednesday 30 September: the longest English weekday and month; 10:58 PM
// the widest twelve-hour time.
final _now = DateTime(2026, 9, 30, 22, 58);

const _sizes = <String, Size>{
  'phone 540': Size(540, 1195),
  'phone 608': Size(608, 1344),
  'phone 412': Size(412, 915),
  'phone 360': Size(360, 800),
  'phone 320': Size(320, 640),
  'landscape 1195': Size(1195, 540),
  'landscape 640': Size(640, 360),
};

Rect _paintedRect(RenderBox box) =>
    MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

Future<void> _pumpShade(
  WidgetTester tester, {
  required Size size,
  required bool twentyFourHour,
  required Locale locale,
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [clockProvider.overrideWith((ref) => Stream.value(_now))],
      child: ShellTheme(
        // Opaque: the test engine draws no backdrop blur.
        data: const ShellThemeData(transparencyMode: ShellTransparencyMode.off),
        child: DenialLocalizationScope(
          locale: locale,
          twentyFourHourClock: twentyFourHour,
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              devicePixelRatio: 2,
              padding: const EdgeInsets.only(top: 32),
              disableAnimations: true,
            ),
            child: Directionality(
              textDirection: direction,
              child: const ShellDefaultTextStyle(
                child: QuickSettingsShade(progress: AlwaysStoppedAnimation(1)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Ends the shade and lets its services' timers run out.
Future<void> _unpump(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

/// The grown clock and the date, the header texts that show the minute or
/// the day.
List<(String, Rect)> _headerTexts(WidgetTester tester) {
  final texts = find.descendant(
    of: find.byKey(const ValueKey('shade-header')),
    matching: find.byType(RichText),
  );
  return [
    for (final element in texts.evaluate())
      if ((element.widget as RichText).text.toPlainText() case final text
          when text.contains('58') || text.contains('30'))
        (text, _paintedRect(element.renderObject! as RenderBox)),
  ];
}

void main() {
  test('the room ends a gap before the actions and never goes negative', () {
    // 540 lp wide at the 1220/3 reference: the actions start at 540 - 28s
    // - 132s, and the room ends 12s before them.
    const scale = 540 / colorOsReferenceShortSide;
    expect(
      ShadeHeaderClock.room(width: 540, scale: scale),
      closeTo(540 - (28 * 2 + 132 + 12) * scale, 1e-9),
    );
    expect(
      ShadeHeaderClock.room(width: 540, scale: scale, endPadding: 30),
      closeTo(540 - 30 - (28 * 2 + 132 + 12) * scale, 1e-9),
    );
    expect(ShadeHeaderClock.room(width: 100, scale: 1), 0);
  });

  testWidgets('the actions are as wide as the room reserves for them', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ShellTheme(
        data: ShellThemeData(),
        child: DenialLocalizationScope(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: ShadeActions(
                onOpenSettings: _noop,
                onEdit: _noop,
                onSave: _noop,
                onOpenPower: _noop,
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(ShadeActions)).width,
      ShadeHeaderClock.actionsWidth,
    );
  });

  for (final twentyFourHour in [false, true]) {
    for (final locale in const [Locale('en'), Locale('zh')]) {
      for (final MapEntry(key: name, value: size) in _sizes.entries) {
        final format = twentyFourHour ? '24-hour' : '12-hour';
        testWidgets(
          'the clock and date stop before the actions: $name, $format, '
          '${locale.languageCode}',
          (tester) async {
            await _pumpShade(
              tester,
              size: size,
              twentyFourHour: twentyFourHour,
              locale: locale,
            );
            final actions = _paintedRect(
              tester.renderObject<RenderBox>(find.byType(ShadeActions)),
            );
            // The shade fills the screen at every scale, so the actions
            // sit at its end inset, below the 1220/3 reference too.
            expect(
              actions.right,
              closeTo(
                size.width -
                    ShadeHeaderClock.inset * colorOsShadeScaleForViewport(size),
                0.5,
              ),
            );
            final texts = _headerTexts(tester);
            expect(texts, hasLength(2), reason: '$texts');
            for (final (text, rect) in texts) {
              expect(
                rect.right,
                lessThanOrEqualTo(actions.left + 0.01),
                reason:
                    '"$text" ends at ${rect.right}, the actions start '
                    'at ${actions.left}',
              );
              expect(rect.left, greaterThanOrEqualTo(0), reason: text);
            }
            await _unpump(tester);
          },
        );
      }
    }
  }

  testWidgets('right to left, the clock stops before the actions too', (
    tester,
  ) async {
    await _pumpShade(
      tester,
      size: _sizes['phone 540']!,
      twentyFourHour: false,
      locale: const Locale('en'),
      direction: TextDirection.rtl,
    );
    final actions = _paintedRect(
      tester.renderObject<RenderBox>(find.byType(ShadeActions)),
    );
    final texts = _headerTexts(tester);
    expect(texts, hasLength(2));
    for (final (text, rect) in texts) {
      expect(
        rect.left,
        greaterThanOrEqualTo(actions.right - 0.01),
        reason: text,
      );
      expect(rect.right, lessThanOrEqualTo(540), reason: text);
    }
    await _unpump(tester);
  });

  testWidgets('a clock with room keeps its full size', (tester) async {
    await _pumpShade(
      tester,
      size: _sizes['landscape 1195']!,
      twentyFourHour: true,
      locale: const Locale('en'),
    );
    final clock = _headerTexts(tester).first.$2;
    expect(clock.height, closeTo(ShadeHeaderClock.expandedFontSize, 1));
    await _unpump(tester);
  });
}

void _noop() {}
