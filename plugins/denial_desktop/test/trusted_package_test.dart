// The reviewer's checks of the surfaces a theme package draws nothing on:
// two whole packages, each with a font whose digits and letters are swapped
// and a drawing for every icon, change live under the PIN pads, the
// keyboard, setup and the power menu. Places, sizes, touches, focus and what
// was typed stay as they are, and no text names a font of the package.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_host.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/src/settings/shell_settings.dart'
    show ShellSoundSettings;
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart' show ShellMediaColors;
import 'package:denial_flutter_sdk/src/theme/shell_theme_files.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/hostile_font.dart' show lyingFont;
import 'support/osk_board.dart';
import 'support/desk_scenes.dart' show deskScenes;
import 'support/flow_scenes.dart' show flowScenes;
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

class _Bridge extends DenialBridge {
  final sent = <String>[];
  @override
  DenialTextInputState get currentTextInputState => oskEditor;
  @override
  void sendKeyboardText(String text) => sent.add(text);
  @override
  void sendKeyboardKey(String key, {bool ctrl = false}) => sent.add('<$key>');
  @override
  void requestTextPrediction({
    required int serial,
    required String word,
    required List<double> touchX,
    required List<double> touchY,
    bool manualCapital = false,
  }) {}
}

class _Settings extends ShellSettingsController {
  @override
  ShellSettings build() =>
      const ShellSettings(sound: ShellSoundSettings(keyboardVibration: false));
}

class _Clips extends ClipboardHistoryController {
  @override
  ClipboardHistoryViewState build() =>
      const ClipboardHistoryViewState(loading: false);
}

class _Layout extends KeyboardConfigurationController {
  @override
  KeyboardConfigurationState build() => const KeyboardConfigurationState();
}

typedef Package = ({ShellDesignTokens tokens, ShellIconFamily? icons});
const own = (tokens: ShellDesignTokens.denial, icons: null);
late Map<ShellKeyboardShape, Package> choices;

Future<Package> install(Directory root, ShellKeyboardShape shape) async {
  final id = shape.name;
  final folder = '${root.path}/$id';
  Directory('$folder/fonts').createSync(recursive: true);
  Directory('$folder/icons').createSync();
  final mono = File(
    '../../packages/denial_flutter_sdk/assets/fonts/JetBrainsMono-Regular.ttf',
  ).readAsBytesSync();
  File('$folder/fonts/JetBrainsMono.ttf').writeAsBytesSync(lyingFont(mono));
  const family = 'JetBrains Mono';
  File('$folder/theme.json').writeAsStringSync(
    jsonEncode({
      'format': 1,
      'id': id,
      'icons': {'stroke': 1.75},
      'shell': {
        'components': {'keyboard': id, 'glyphs': 'bare'},
        'fontFamily': family,
        'type': {
          'roles': {
            'base': {
              'fontFamily': family,
              'fontFamilyFallback': [family],
            },
          },
        },
      },
    }),
  );
  for (final item in ShellIconMeanings.shell.entries) {
    for (final name in [item.key, if (item.value) '${item.key}.on']) {
      File('$folder/icons/$name.svg').writeAsStringSync(
        '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="8"/></svg>',
      );
    }
  }
  final reader = ShellThemeFiles([root.path]);
  final token = (await reader.read(id))!;
  final icons = reader.iconsOf(id)!;
  expect(token.fontFamily, isNot(family));
  expect(token.fontFamily, isNotEmpty);
  expect(token.type.roles.base.fontFamilyFallback, contains(token.fontFamily));
  expect(token.components.keyboard, shape);
  expect(icons.glyph('search'), isNotNull);
  double width(String name) {
    final p = TextPainter(
      text: TextSpan(
        text: 'Mill 12',
        style: TextStyle(fontFamily: name, fontSize: 30),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  expect(width(token.fontFamily), isNot(width('Unused family')));
  expect(
    width(family),
    isNot(width(token.fontFamily)),
    reason: 'family name must not resolve to package face',
  );
  expect(surfaceTheme(token).trusted.text.base.fontFamily, family);
  final file = File('$folder/theme.json');
  file.writeAsStringSync(
    jsonEncode({
      'format': 1,
      'id': id,
      'shell': {'fontFamily': false},
    }),
  );
  expect(await reader.read(id), same(token));
  expect(reader.iconsOf(id), same(icons));
  final empty = ShellThemeFiles([root.path]);
  final first = await empty.read(id);
  expect(first, isNull);
  expect(
    ShellThemeCatalog([]).resolve(id, file: first),
    same(ShellDesignTokens.denial),
  );
  return (tokens: token, icons: icons);
}

SurfaceScene wrap(
  SurfaceScene scene,
  ValueNotifier<Package> active, {
  String? userFont,
}) => (
  name: scene.name,
  then: scene.then,
  overrides: scene.overrides,
  build: (size, props) => ValueListenableBuilder<Package>(
    valueListenable: active,
    child: scene.build(size, props),
    builder: (context, value, child) => ShellIconScope(
      family: value.icons,
      child: AnimatedShellTheme(
        data: surfaceTheme(value.tokens).copyWith(fontFamily: userFont),
        duration: const Duration(milliseconds: 160),
        child: ShellDefaultTextStyle(child: child!),
      ),
    ),
  ),
);

Set<String> families(Finder finder) {
  final names = <String>{};
  void visit(InlineSpan s) {
    if (s.style?.fontFamily case final String font) names.add(font);
    names.addAll(s.style?.fontFamilyFallback ?? const <String>[]);
    if (s is TextSpan) s.children?.forEach(visit);
  }

  final labels = find
      .descendant(of: finder, matching: find.byType(RichText))
      .evaluate();
  expect(labels, isNotEmpty);
  for (final e in labels) {
    visit((e.widget as RichText).text);
  }
  return names;
}

final forbidden = <String>{};
Future<void> switchTo(
  WidgetTester t,
  ValueNotifier<Package> active,
  Package value,
  void Function() check,
) async {
  active.value = value;
  for (final ms in [0, 80, 100, 500]) {
    await t.pump(Duration(milliseconds: ms));
    check();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // A face as wide as a phone's, not the test font's squares.
    await ui.loadFontFromList(
      File(
        '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/RobotoFlex.ttf',
      ).readAsBytesSync(),
      fontFamily: 'Roboto',
    );
    final dir = Directory.systemTemp.createTempSync('review-widget-');
    try {
      choices = {
        for (final shape in ShellKeyboardShape.values)
          shape: await install(dir, shape),
      };
      for (final package in choices.values) {
        forbidden.add(package.tokens.fontFamily);
        forbidden.add(package.icons!.glyph('search')!.font);
      }
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
  test('armed Power off foreground contrast for an accepted error ink', () {
    final tokens = tokensOf({
      'colors': {
        'dark': {'performanceBad': '#aaaaaa'},
        'light': <String, Object?>{},
      },
    });
    final theme = surfaceTheme(tokens, colors: tokens.colors.dark).trusted;
    final ratio = shellContrast(theme.onBad, theme.colors.performanceBad);
    expect(ratio, greaterThanOrEqualTo(3));
    // On a tint of itself as well, as thin as an accepted one can be.
    for (final surface in [
      theme.colors.panelBackground,
      theme.colors.surfaceContainerHighest,
    ]) {
      for (final tint in [0.14, 0.18]) {
        final fill = Color.alphaBlend(
          theme.colors.performanceBad.withValues(alpha: tint),
          surface,
        );
        expect(
          shellContrast(theme.badOnTint(tint, surface), fill),
          greaterThanOrEqualTo(3),
        );
      }
    }
  });
  test('private icon families should not be accepted as text families', () {
    final actual = choices.values.first.icons!.glyph('search')!.font;
    expect(() => tokensOf({'fontFamily': actual}), throwsFormatException);
    final theme = surfaceTheme(
      ShellDesignTokens(id: 'compiled', fontFamily: actual),
    );
    expect(theme.trusted.text.base.fontFamily, isNot(actual));
  });
  test('Denial\'s own inks on what is dangerous stay as they are', () {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      final theme = surfaceTheme(ShellDesignTokens.denial, colors: colors);
      expect(theme.onBad, ShellMediaColors.contrastLight);
      for (final surface in [
        colors.panelBackground,
        colors.surfaceContainerHigh,
      ]) {
        for (final tint in [0.14, 0.15, 0.18]) {
          expect(theme.badOnTint(tint, surface), colors.performanceBad);
        }
      }
    }
  });
  test('a translucent error ink is judged as it is drawn', () {
    final tokens = tokensOf({
      'colors': {
        'dark': {'panelBackground': '#343a45', 'performanceBad': '#60ffffff'},
        'light': <String, Object?>{},
      },
    });
    final theme = surfaceTheme(tokens, colors: tokens.colors.dark).trusted;
    final panel = theme.colors.panelBackground;
    final fill = Color.alphaBlend(
      theme.colors.performanceBad.withValues(alpha: .18),
      panel,
    );
    final ink = theme.badOnTint(.18, panel);
    final ratio = shellContrast(Color.alphaBlend(ink, fill), fill);
    expect(ratio, greaterThanOrEqualTo(3));
  });
  test('private icon families should not be accepted as text families', () {
    final actual = choices.values.first.icons!.glyph('search')!.font;
    for (final name in [
      actual,
      choices.values.first.tokens.fontFamily,
      ' ${actual.toUpperCase()} ',
      'theme-icons-0',
    ]) {
      expect(() => tokensOf({'fontFamily': name}), throwsFormatException);
      expect(
        () => tokensOf({
          'type': {
            'roles': {
              'base': {
                'fontFamilyFallback': ['Roboto', name],
              },
            },
          },
        }),
        throwsFormatException,
      );
      final theme = surfaceTheme(
        ShellDesignTokens(id: 'compiled', fontFamily: name),
      );
      expect(theme.trusted.text.base.fontFamily, isNot(name));
      expect(
        surfaceTheme(own.tokens)
            .copyWith(fontFamily: name)
            .trusted
            .text
            .base
            .fontFamily,
        isNot(name),
      );
    }
  });
  testWidgets('setup\'s mismatch glyph can be read on its own error fill', (
    t,
  ) async {
    final sample = flowScenes.firstWhere((it) => it.scene.name == 'setup');
    final token = tokensOf({
      'colors': {
        'dark': {'background': '#343a45', 'performanceBad': '#848484'},
        'light': <String, Object?>{},
      },
    });
    final c = token.colors.dark;
    await pumpSurface(
      t,
      sample.scene,
      sample.size,
      token,
      face: 'Roboto',
      colors: c,
    );
    Future<void> next() async {
      await t.tap(
        find.text('Skip').evaluate().isEmpty
            ? find.text('Next')
            : find.text('Skip'),
      );
      for (var j = 0; j < 3; j++) {
        await t.pump(const Duration(seconds: 1));
      }
    }

    for (var i = 0; i < 10 && find.text('Username').evaluate().isEmpty; i++) {
      await next();
    }
    expect(find.text('Username'), findsOneWidget);
    await t.enterText(find.byType(EditableText).first, 'Ada');
    await t.pump();
    await next();
    await t.enterText(find.byType(EditableText).first, 'different1');
    await t.enterText(find.byType(EditableText).last, 'different2');
    await t.pump();
    await next();
    expect(find.text('The passwords differ.'), findsOneWidget);
    final notice = _named('_Notice');
    final ink = t
        .widget<ShellIcon>(
          find.descendant(of: notice, matching: find.byType(ShellIcon)),
        )
        .color!;
    final box = t.widget<Container>(
      find.descendant(of: notice, matching: find.byType(Container)).first,
    );
    final bg = Color.alphaBlend(
      (box.decoration! as BoxDecoration).color!,
      c.background,
    );
    final ratio = shellContrast(Color.alphaBlend(ink, bg), bg);
    final words = t
        .widget<Text>(find.text('The passwords differ.'))
        .style!
        .color!;
    expect(shellDrawnContrast(words, bg), greaterThanOrEqualTo(3));
    await settleSurface(t);
    expect(ratio, greaterThanOrEqualTo(3));
  });
  testWidgets('setup action label during a live switch', (t) async {
    final sample = flowScenes.firstWhere((it) => it.scene.name == 'setup');
    final active = ValueNotifier<Package>(own);
    await pumpSurface(
      t,
      wrap(sample.scene, active),
      sample.size,
      own.tokens,
      face: 'Roboto',
    );
    for (var i = 0; i < 10 && find.text('Username').evaluate().isEmpty; i++) {
      await t.tap(
        find.text('Skip').evaluate().isEmpty
            ? find.text('Next')
            : find.text('Skip'),
      );
      for (var j = 0; j < 3; j++) {
        await t.pump(const Duration(seconds: 1));
      }
    }
    expect(find.text('Username'), findsOneWidget);
    await t.enterText(find.byType(EditableText).first, 'Ada');
    await t.pump();
    await switchTo(t, active, choices.values.first, () {});
    final fields = families(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == '_SetupField'),
    );
    final buttons = families(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == '_SetupButton'),
    );
    await settleSurface(t);
    expect(fields.intersection(forbidden), isEmpty);
    expect(buttons.intersection(forbidden), isEmpty);
  });
  for (final size in [
    const Size(700, 1195),
    const Size(608, 1344),
    const Size(360, 640),
  ]) {
    testWidgets('power popup $size absolute glyph and touch', (t) async {
      final scene = deskScenes
          .firstWhere((it) => it.scene.name == 'power-menu')
          .scene;
      final active = ValueNotifier<Package>(choices.values.last);
      await pumpSurface(
        t,
        wrap(scene, active, userFont: 'Roboto'),
        size,
        own.tokens,
        face: 'Roboto',
      );
      final buttons = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_MobilePowerButton',
      );
      expect(buttons, findsNWidgets(4));
      for (final button in buttons.evaluate()) {
        final line = find.descendant(
          of: find.byElementPredicate((e) => e == button),
          matching: find.byType(ShellLineIcon),
        );
        final paint = find.descendant(
          of: line,
          matching: find.byType(CustomPaint),
        );
        final bounds = t.getRect(paint);
        final disc = t.getRect(line);
        final hit = rectOf(button);
        expect(bounds.size, const Size.square(32));
        expect(disc.size, const Size.square(76));
        expect(bounds.center, disc.center);
        expect(hit.contains(disc.center), isTrue);
        expect(hit.width, greaterThanOrEqualTo(76));
        expect((Offset.zero & size).contains(hit.topLeft), isTrue);
        expect((Offset.zero & size).contains(hit.bottomRight), isTrue);
        for (final offset in const [
          Offset.zero,
          Offset(-37, 0),
          Offset(37, 0),
          Offset(0, -37),
          Offset(0, 37),
        ]) {
          final hitAt = t.hitTestOnBinding(disc.center + offset).path;
          expect(
            hitAt.any((entry) => entry.target == button.renderObject),
            isTrue,
          );
        }
      }
      await settleSurface(t);
    });
  }
  for (final entry in pinSizes.entries) {
    final size = entry.value;
    for (final sim in [false, true]) {
      testWidgets('${entry.key}, ${sim ? 'SIM' : 'PIN'}', (t) async {
        final active = ValueNotifier<Package>(own);
        await pumpSurface(
          t,
          wrap(pinScene(sim: sim), active),
          size,
          own.tokens,
        );
        expect(digitKeys(), hasLength(10));
        for (final key in digitKeys().take(sim ? 4 : 6).toList()) {
          await t.tapAt(rectOf(key).center);
          await t.pump();
        }
        await t.pump(const Duration(seconds: 1));
        final seen = <String>{};
        final focus = FocusManager.instance.primaryFocus;
        final stage = t.element(
          find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_PinStageFrame',
          ),
        );
        void check() {
          expect(FocusManager.instance.primaryFocus, same(focus));
          expect(stage.mounted, isTrue);
          expect(_padFaults(t, size, icons: sim ? 2 : 1), isEmpty);
          final dots = find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_PinDots',
          );
          expect((t.widget(dots) as dynamic).filled, sim ? 4 : 6);
          final frame = find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_PinStageFrame',
          );
          seen.addAll(families(frame));
        }

        check();
        for (final target in choices.values) {
          await switchTo(t, active, target, check);
        }
        for (final key in iconKeys()) {
          final line = find.descendant(
            of: find.byElementPredicate((e) => e == key),
            matching: find.byType(ShellLineIcon),
          );
          final paint = find.descendant(
            of: line,
            matching: find.byType(CustomPaint),
          );
          final rect = rectOf(key);
          expect(t.getSize(paint).width, closeTo(.32 * rect.width, .01));
          expect(t.getSize(paint).height, closeTo(.32 * rect.height, .01));
        }
        final rect = rectOf(digitKeys()[5]);
        final contrast = await drawnContrast(
          t,
          Rect.fromCenter(
            center: rect.center,
            width: rect.width * .4,
            height: rect.height * .58,
          ),
        );
        await switchTo(t, active, own, check);
        await settleSurface(t);
        expect(contrast, greaterThanOrEqualTo(3));
        expect(seen.intersection(forbidden), isEmpty);
      });
    }
    testWidgets('${entry.key}, keyboard', (t) async {
      final gestures = GestureBinding.instance;
      final previous = gestures.resamplingEnabled;
      gestures.resamplingEnabled = false;
      addTearDown(() => gestures.resamplingEnabled = previous);
      final active = ValueNotifier<Package>(own);
      final board = OskBoard(t, size);
      final bridge = _Bridge();
      final h =
          ReferenceShellMetrics.edgePanelHeight(
            size,
            shortcuts: false,
            shape: (split: false, height: 1),
          ) -
          ReferenceShellMetrics.oskHandleHeight;
      final SurfaceScene scene = (
        name: 'keyboard',
        overrides: () => [
          denialBridgeProvider.overrideWithValue(bridge),
          keyboardConfigurationProvider.overrideWith(_Layout.new),
          clipboardHistoryProvider.overrideWith(_Clips.new),
          shellSettingsProvider.overrideWith(_Settings.new),
        ],
        then: null,
        build: (size, props) => Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: size.width,
            height: h,
            child: ShellOskHost(bridge: bridge),
          ),
        ),
      );
      await pumpSurface(t, wrap(scene, active), size, own.tokens);
      final seen = <String>{};
      final places = [for (final cap in board.drawn) (cap.label, cap.rect)];
      expect(places.length, greaterThan(20));
      void check() {
        expect(board.drawn.length, places.length);
        for (final (i, cap) in board.drawn.indexed) {
          final (label, base) = places[i];
          expect(cap.label, label);
          expect(cap.rect.left, closeTo(base.left, 0.01));
          expect(cap.rect.right, closeTo(base.right, 0.01));
          expect(cap.rect.center.dy, closeTo(base.center.dy, 0.01));
          expect(
            cap.rect.top - base.top,
            anyOf(closeTo(0, .01), inInclusiveRange(1.99, 2.51)),
          );
        }
        for (final cap in board.drawn) {
          expect((Offset.zero & size).contains(cap.rect.center), isTrue);
          expect(cap.rect.shortestSide, greaterThanOrEqualTo(16));
        }
        seen.addAll(families(find.byType(ShellOskPanel)));
      }

      check();
      for (final target in [...choices.values, own]) {
        await switchTo(t, active, target, check);
        await board.tap('a');
        await board.tap('Backspace');
        await board.rest();
        expect(bridge.sent, ['a', '<BackSpace>']);
        bridge.sent.clear();
      }
      await settleSurface(t);
      expect(seen.intersection(forbidden), isEmpty);
    });
  }
}

// Copy of pinned test helper, extended to locate a painted line icon.
Finder _named(String type) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == type);
List<String> _padFaults(
  WidgetTester tester,
  Size size, {
  int icons = 0,
  EdgeInsets inset = EdgeInsets.zero,
}) {
  final screen = inset.deflateRect(Offset.zero & size).inflate(0.01);
  final faults = <String>[];
  final digits = digitKeys();
  final glyphs = iconKeys();
  if (digits.length != 10) faults.add('${digits.length} digits');
  if (glyphs.length != icons) faults.add('${glyphs.length} glyph keys');
  final keys = [...digits, ...glyphs];
  final rects = [for (final key in keys) rectOf(key)];
  for (final (index, key) in keys.indexed) {
    final rect = rects[index];
    final name = index < digits.length ? 'key $index' : 'glyph key';
    if (!screen.contains(rect.topLeft) || !screen.contains(rect.bottomRight)) {
      faults.add('$name off screen at $rect');
      continue;
    }
    if (rect.shortestSide < leastKey - 0.01) {
      faults.add('$name only ${rect.shortestSide}');
    }
    for (final (dx, dy) in const [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]) {
      final at = rect.center + Offset(dx * rect.width, dy * rect.height) * 0.45;
      final hit = tester.hitTestOnBinding(at).path.any((entry) {
        var node = entry.target is RenderObject
            ? entry.target as RenderObject
            : null;
        while (node != null && node != key.renderObject) {
          node = node.parent;
        }
        return node != null;
      });
      if (!hit) faults.add('$name not hit at $at');
    }
    final label = find
        .descendant(
          of: find.byElementPredicate((element) => element == key),
          matching: find.byWidgetPredicate(
            (w) => w is RichText || w is ShellLineIcon,
          ),
        )
        .evaluate()
        .first;
    final box = rectOf(label);
    if (!rect.inflate(0.5).contains(box.topLeft) ||
        !rect.inflate(0.5).contains(box.bottomRight)) {
      faults.add('$name label outside it: $box in $rect');
    }
    if (box.height < 9) faults.add('$name label only ${box.height} tall');
    for (final (other, there) in rects.indexed) {
      if (other > index && rect.deflate(0.01).overlaps(there)) {
        faults.add('$name overlaps another');
      }
    }
  }
  if (rects.isEmpty) return faults;
  final pad = rects.reduce((a, b) => a.expandToInclude(b)).deflate(0.01);
  for (final element in [
    ..._named('_PinDots').evaluate(),
    ..._named('_PinLink').evaluate(),
    ...find.text('Enter PIN').evaluate(),
    ...find.byKey(const ValueKey('fingerprint-rejected')).evaluate(),
  ]) {
    final rect = rectOf(element);
    if (rect.isFinite && !rect.isEmpty && rect.overlaps(pad)) {
      faults.add('${element.widget.runtimeType} over the pad: $rect on $pad');
    }
  }
  return faults;
}
