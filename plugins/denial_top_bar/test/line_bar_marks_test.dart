// What is on, on the strip: plugins' marks are drawn as Do Not Disturb is,
// glyph and words with room for them, the glyph alone without, and nothing
// while they are off.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'support/bar_scene.dart';

const _line = ShellDesignTokens(id: 'line', topBar: ShellTopBarTokens.line);

/// Words as wide as real ones: the test font's letters are all squares.
const _face = 'Real';

final _on = StateProvider.family<bool, String>((ref, label) => true);

class _Mark implements ShellStatusMark {
  const _Mark(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  String get id => 'test.$label';

  @override
  StatusMarkState? watch(BuildContext context, WidgetRef ref) =>
      ref.watch(_on(label)) ? StatusMarkState(icon: icon, label: label) : null;
}

const _marks = <ShellStatusMark>[
  _Mark(Icons.vpn_lock_rounded, 'Tailscale'),
  _Mark(Icons.coffee_outlined, 'Caffeine'),
  _Mark(Icons.mode_fan_off_outlined, 'Silent mode'),
];

const _labels = ['Tailscale', 'Caffeine', 'Silent mode'];

Finder _key(String name) => find.byKey(ValueKey<String>(name));
Finder _mark(String label) => _key('system-bar-mark-$label');
Finder get _dnd => _key('system-bar-do-not-disturb');

void main() {
  setUpAll(() async {
    final font = File(
      '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/'
      'RobotoFlex.ttf',
    );
    await ui.loadFontFromList(font.readAsBytesSync(), fontFamily: _face);
  });

  final full = BarFacts(
    doNotDisturb: true,
    playing: true,
    tray: barStates['many']!.tray,
    gpus: const ['AMD', 'NV'],
  );

  testWidgets('with room, a mark is what Do Not Disturb is', (tester) async {
    await pumpBar(
      tester,
      const Size(1920, 200),
      tokens: _line,
      facts: full,
      marks: _marks,
    );
    final theme = ShellTheme.of(tester.element(_key('bar-board')));
    TextStyle style(String words) =>
        tester.widget<Text>(find.text(words)).style!;
    final quiet = style('Do Not Disturb');
    expect(quiet.color, theme.accentInk);
    var before = tester.getRect(_dnd);
    for (final label in _labels) {
      expect(style(label), quiet);
      final rect = tester.getRect(_mark(label));
      // One group: each stands next to the one before it, as deep as it is.
      expect(rect.left, moreOrLessEquals(before.right), reason: label);
      expect(rect.top, before.top);
      expect(rect.height, before.height);
      before = rect;
    }
  });

  testWidgets('540 wide, all of them are glyphs in sight', (tester) async {
    const size = Size(540, 400);
    await pumpBar(
      tester,
      size,
      tokens: _line,
      facts: full,
      marks: _marks,
      fontFamily: _face,
    );
    expect(tester.takeException(), isNull);
    var before = tester.getRect(_dnd);
    expect(before.left, greaterThanOrEqualTo(0));
    for (final label in _labels) {
      expect(find.text(label), findsNothing);
      final rect = tester.getRect(_mark(label));
      expect(rect.left, moreOrLessEquals(before.right), reason: label);
      expect(rect.width, before.width);
      before = rect;
    }
    expect(
      before.right,
      lessThan(tester.getRect(_key('system-bar-media')).left),
    );
    expect(
      tester.getRect(_key('system-bar-clock-button')).right,
      lessThanOrEqualTo(540),
    );
    // Without words a click says what it is.
    await tester.tap(_mark('Tailscale'));
    await tester.pumpAndSettle();
    expect(find.text('Tailscale'), findsOneWidget);
  });

  for (final width in [540.0, 800.0, 1280.0, 1920.0]) {
    testWidgets('a mark that goes off leaves nothing at $width', (
      tester,
    ) async {
      final size = Size(width, 200);
      const facts = BarFacts();
      await pumpBar(tester, size, tokens: _line, facts: facts);
      final bare = tester.getRect(_key('system-bar-media'));
      await pumpBar(tester, size, tokens: _line, facts: facts, marks: _marks);
      for (final label in _labels) {
        expect(_mark(label), findsOneWidget);
      }
      final container = ProviderScope.containerOf(
        tester.element(_key('bar-board')),
      );
      for (final label in _labels) {
        container.read(_on(label).notifier).state = false;
      }
      await tester.pumpAndSettle();
      for (final label in _labels) {
        expect(_mark(label), findsNothing);
      }
      expect(tester.getRect(_key('system-bar-media')), bare);
    });
  }

  testWidgets('more than any bar holds goes into More, by name', (
    tester,
  ) async {
    final many = [
      for (var i = 0; i < 14; i += 1) _Mark(Icons.coffee_outlined, 'Mark $i'),
    ];
    await pumpBar(
      tester,
      const Size(540, 900),
      tokens: _line,
      facts: full,
      marks: many,
    );
    expect(tester.takeException(), isNull);
    expect(_dnd, findsOneWidget);
    expect(_mark('Mark 0'), findsNothing);
    await tester.tap(_key('system-bar-more'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 14; i += 1) {
      expect(find.text('Mark $i'), findsOneWidget);
    }
  });

  for (final height in [420.0, 540.0, 1080.0]) {
    testWidgets('a side edge $height high keeps them', (tester) async {
      await pumpBar(
        tester,
        Size(800, height),
        tokens: _line,
        side: PanelEdge.left,
        facts: full,
        marks: _marks,
      );
      expect(tester.takeException(), isNull);
      for (final label in _labels) {
        expect(tester.getRect(_mark(label)).bottom, lessThan(height));
      }
    });
  }

  // See-through inks, near the faintest a theme file may have.
  for (final mode in ['dark', 'light']) {
    for (final surfaces in [null, ShellSurfaces.opaque]) {
      testWidgets(
        '$mode, ${surfaces?.name ?? 'the user\'s own'}: every ink is read at 3:1',
        (tester) async {
          final tokens = ShellThemeFile.tokens(
            {
              'topBar': {'style': 'line'},
              'colors': {
                for (final (name, ink) in [
                  ('dark', 'e6e0e9'),
                  ('light', '1d1b20'),
                ])
                  name: {'textSecondary': '#99$ink', 'textTertiary': '#94$ink'},
              },
            },
            'faint',
            [],
            surfaces: surfaces,
          );
          await pumpBar(
            tester,
            const Size(1920, 200),
            tokens: tokens,
            colors: mode == 'dark' ? tokens.colors.dark : tokens.colors.light,
            facts: full,
            marks: _marks,
          );
          final theme = ShellTheme.of(tester.element(_key('bar-board')));
          final ground = theme
              .surface(ShellSurfaceTier.ground)
              .withValues(alpha: 1);
          final inks = {
            for (final icon in tester.widgetList<Icon>(find.byType(Icon)))
              '${icon.icon}': icon.color!,
            for (final text in tester.widgetList<Text>(find.byType(Text)))
              text.data ?? '': text.style!.color!,
          };
          expect(inks.length, greaterThan(8));
          for (final MapEntry(key: name, value: ink) in inks.entries) {
            expect(
              shellDrawnContrast(ink, ground),
              greaterThanOrEqualTo(3),
              reason: name,
            );
          }
        },
      );
    }
  }
}
