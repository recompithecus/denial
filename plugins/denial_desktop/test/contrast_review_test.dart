// An independent reviewer's theme packages, read from files as the shell reads
// them, against what someone unlocks, types and confirms with: inks where
// they are painted, most of them measured in the picture, and lengths at
// both ends of what a file may say. No host session and no power actions.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart'
    show PinKeypad;
import 'package:denial_flutter_sdk/applications.dart'
    show
        DesktopApp,
        DesktopAppDetails,
        DesktopAppDetailsReader,
        AppImageInstaller,
        desktopAppDetailsReaderProvider;
import 'package:denial_flutter_sdk/settings.dart'
    show fingerprintDeviceProvider;
import 'package:denial_flutter_sdk/state.dart'
    show
        NetworkConnectivityController,
        NetworkConnectivityState,
        networkConnectivityProvider;
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_files.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/flow_scenes.dart';
import 'support/osk_board.dart' show OskBoard, oskEditor;

import 'package:denial_desktop/src/widgets/osk/osk_glyphs.dart'
    show OskGlyph, OskGlyphShape;

import 'support/floating_scenes.dart';
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

part 'support/contrast_fixtures.dart';
part 'support/protected_lengths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepare);
  for (final id in ['neutral', 'flat', 'coal', 'chalk']) {
    for (final app in [false, true]) {
      testWidgets('$id ${app ? 'app' : 'lock'} password submit arrow', (
        t,
      ) async {
        await show(t, app ? verificationScene() : pinScene(password: true), id);
        final submit = named('_MobileLockSubmitButton');
        final glyph = find.descendant(
          of: submit,
          matching: find.byType(ShellBuiltInIcon),
        );
        final color = t.widget<ShellBuiltInIcon>(glyph).color!;
        final fill =
            (t
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: submit,
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as BoxDecoration)
                .color!;
        final crop = Rect.fromCenter(
          center: t.getCenter(glyph),
          width: 21,
          height: 21,
        );
        final ratio = await pixels(t, crop);
        printOnFailure(
          '$id app=$app submit center $crop foreground=$color fill=$fill actual=${contrast(color, fill)} pixel=$ratio',
        );
        await settleSurface(t);
        expect(contrast(color, fill), greaterThanOrEqualTo(3));
        expect(ratio, greaterThanOrEqualTo(2.95));
      });
    }
  }
  testWidgets('setup primary button with coal', (t) async {
    await show(
      t,
      flowScenes.firstWhere((s) => s.scene.name == 'setup').scene,
      'coal',
    );
    final primary = find.byWidgetPredicate(
      (w) =>
          w.runtimeType.toString() == '_SetupButton' &&
          (w as dynamic).primary == true &&
          (w as dynamic).onPressed != null,
    );
    final word = find
        .descendant(of: primary, matching: find.byType(Text))
        .first;
    final ratio = await pixels(t, t.getRect(word));
    printOnFailure(
      'setup enabled primary ${t.widget<Text>(word).data}: pixels=$ratio',
    );
    await settleSurface(t);
    expect(ratio, greaterThanOrEqualTo(2.95));
  });
  testWidgets('PIN letters and mismatch outlines on their actual fill', (
    t,
  ) async {
    await show(t, setupKeypad('signal'), 'signal');
    final dot = await pixels(t, t.getRect(named('_PinDots')));
    final letter = await pixels(t, t.getRect(find.text('ABC')));
    final digit = await pixels(t, t.getRect(find.text('2')));
    printOnFailure(
      'setup keypad on signal: mismatch dots=$dot, ABC=$letter, digit=$digit',
    );
    await settleSurface(t);
    expect([digit, letter, dot], everyElement(greaterThanOrEqualTo(2.95)));
  });
  for (final app in [false, true]) {
    testWidgets('composited password and caret app=$app', (t) async {
      await show(
        t,
        app ? verificationScene() : pinScene(password: true),
        'edges',
      );
      final field = t.widget<EditableText>(find.byType(EditableText).first);
      final ground = Color.alphaBlend(light.withValues(alpha: .72), dark);
      final ratios = [
        for (final ink in [field.style.color!, field.cursorColor])
          contrast(ink, ground),
      ];
      final selection = Color.alphaBlend(field.selectionColor!, ground);
      ratios.add(contrast(field.style.color!, selection));
      printOnFailure('edges field $ground dots, caret, selected dots $ratios');
      await settleSurface(t);
      expect(ratios, everyElement(greaterThanOrEqualTo(3)));
    });
  }
  testWidgets('app verification password link on black', (t) async {
    await show(t, verificationScene(pinLength: 6), 'chalk');
    final link = find.text('Use password');
    final ratio = await pixels(t, t.getRect(link));
    printOnFailure('Use password on black $ratio');
    await settleSurface(t);
    expect(ratio, greaterThanOrEqualTo(2.95));
  });
  testWidgets(
    'desktop password caret on a translucent white field over a black panel',
    (t) async {
      final sample = flowScenes.firstWhere(
        (s) => s.scene.name == 'lock-desktop',
      );
      await show(t, sample.scene, 'mist', size: sample.size);
      final field = t.widget<EditableText>(find.byType(EditableText).first);
      final panel = t.widget<DecoratedBox>(
        find.byKey(const ValueKey<String>('desktop-lock-authentication-panel')),
      );
      final ground = (panel.decoration as BoxDecoration).color!;
      final boxes = t.widgetList<DecoratedBox>(
        find.ancestor(
          of: find.byType(EditableText).first,
          matching: find.byType(DecoratedBox),
        ),
      );
      final fill = boxes
          .map((w) => w.decoration)
          .whereType<BoxDecoration>()
          .firstWhere(
            (d) => d.color == packages['mist']!.colors.surfaceContainerHigh,
          )
          .color!;
      final drawn = Color.alphaBlend(fill, ground);
      final actual = contrast(field.cursorColor, drawn);
      printOnFailure(
        'mist desktop panel=$ground field=$fill actual=$drawn cursor=${field.cursorColor} nominal=${contrast(field.cursorColor, light)} ratio=$actual',
      );
      await settleSurface(t);
      expect(actual, greaterThanOrEqualTo(3));
    },
  );
  test('translucent status on unarmed and armed power button', () {
    final theme = packages['shine']!.trusted;
    final panel = theme.panelColor(theme.colors.panelBackground);
    final bad = theme.colors.performanceBad;
    for (final share in [0.14, 0.18, bad.a]) {
      final fill = Color.alphaBlend(bad.withValues(alpha: share), panel);
      final ink = share == bad.a ? theme.onBad : theme.badOnTint(share, panel);
      printOnFailure(
        'status $share fill=$fill ink=$ink ratio=${contrast(ink, fill)}',
      );
      expect(contrast(ink, fill), greaterThanOrEqualTo(3));
    }
  });
  testWidgets('shift on with white tiers and the default user accent', (
    t,
  ) async {
    final board = OskBoard(t, phone);
    final theme = packages['chalk']!;
    await board.show(
      theme.tokens,
      colors: theme.colors,
      split: false,
      editor: oskEditor,
      fresh: true,
      around: (child) => RepaintBoundary(key: surfaceBoard, child: child),
    );
    await board.tap('Shift');
    await board.rest();
    final arrow = find
        .byWidgetPredicate(
          (w) => w is OskGlyph && w.shape == OskGlyphShape.shiftOn,
        )
        .first;
    final color = t.widget<OskGlyph>(arrow).color;
    final fill =
        (t
                    .widget<DecoratedBox>(
                      find
                          .ancestor(
                            of: arrow,
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color!;
    final box = t.renderObject<RenderBox>(arrow);
    final parent = t.renderObject<RenderBox>(find.byKey(surfaceBoard));
    final crop = MatrixUtils.transformRect(
      box.getTransformTo(parent),
      Offset.zero & box.size,
    );
    final ratio = await pixels(t, crop);
    printOnFailure(
      'shift on: glyph=$color fill=$fill actual=${contrast(color, fill)} pixel=$ratio',
    );
    await settleSurface(t);
    expect(contrast(color, fill), greaterThanOrEqualTo(3));
  });
  test(
    'on switches retain a visible knob even when button fills are neutral',
    () {
      final results = <String, double>{};
      for (final id in ['coal', 'chalk', 'neutral', 'flat']) {
        final theme = packages[id]!.trusted;
        results[id] = contrast(theme.onMarkInk, theme.onMark);
      }
      printOnFailure('switch knob/track $results');
      expect(results.values, everyElement(greaterThanOrEqualTo(3)));
    },
  );
  test('limited tint preserves originally readable text', () {
    final theme = packages['opposite']!;
    final c = theme.colors;
    final fill = theme.tintUnder(c.textPrimary, [c.textPrimary], c.background);
    final ground = Color.alphaBlend(fill, c.background);
    printOnFailure(
      'opposite limited veil alpha=${fill.a} ratio=${contrast(c.textPrimary, ground)}',
    );
    expect(contrast(c.textPrimary, ground), greaterThanOrEqualTo(3));
  });
  protectedLengths();
}
