// What someone reads and hits to unlock, to type, to say who they are, to
// allow something or to switch off is never drawn from a theme package's
// files: under a package whose font has its digits and letters swapped and
// whose icons are another's, each of those surfaces is drawn as without
// them, to the pixel, before, during and after a live change of theme. What
// was typed is still there after it.
import 'dart:io';

import 'package:denial_desktop/src/state/mobile_quick_tile_layout.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/connectivity/bluetooth_detail_surface.dart';
import 'package:denial_desktop/src/widgets/connectivity/connection_prompt.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/src/icons/shell_line_drawings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/rendering.dart' show ShellWallpaper;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:flutter_test/flutter_test.dart';

import 'support/desk_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/flow_scenes.dart';
import 'support/hostile_font.dart';
import 'support/hostile_icons.dart';
import 'support/osk_board.dart';
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

const _phone = Size(608, 1344);

typedef _Look = ({ShellThemeData theme, ShellIconFamily? icons});

/// [scene] under a look that changes without the scene being built again,
/// as the shell's does.
SurfaceScene _under(ValueNotifier<_Look> look, SurfaceScene scene) => (
  name: scene.name,
  overrides: scene.overrides,
  build: (size, props) => ValueListenableBuilder(
    valueListenable: look,
    builder: (context, look, child) => ShellIconScope(
      family: look.icons,
      child: ShellTheme(
        data: look.theme,
        child: ShellDefaultTextStyle(child: child!),
      ),
    ),
    child: scene.build(size, props),
  ),
  then: scene.then,
);

SurfaceScene _prompt({required bool phone}) => (
  name: 'prompt',
  overrides: () => const [],
  build: (size, props) {
    final prompt = ConnectionPrompt(
      title: 'Pair with Keyboard 0123?',
      message: 'Check that it shows 456789.',
      fieldLabel: 'Code',
      controller: _code,
      focusNode: _focus,
      error: 'Wrong code, 2 tries left',
      cancelLabel: 'Deny',
      onCancel: () {},
      submitLabel: 'Allow',
      onSubmit: () {},
    );
    return Center(
      child: SizedBox(
        width: 520,
        child: phone
            ? QuickTileDialogGrid(
                geometry: const QuickTileGridGeometry(
                  column: 120,
                  gutter: 12,
                  capsule: 72,
                ),
                child: prompt,
              )
            : prompt,
      ),
    );
  },
  then: null,
);

final _code = TextEditingController();
final _focus = FocusNode();

/// The lock's face is the theme's beside these; every other surface is
/// covered whole.
const _onTheFace = {
  'the PIN pad',
  'the SIM pad',
  'a rejected finger',
  'the password',
  'the desk\'s lock',
};

/// A device to trust, one to unpair and what went wrong; a network that asks
/// for a password. On the phone and on the desk.
class _Bluetooth extends SceneBluetooth {
  @override
  BluetoothState build() => super.build().copyWith(error: 'failed');
}

SurfaceScene _connections(SurfaceScene scene, {required bool desk}) => (
  name: scene.name,
  overrides: scene.overrides,
  build: (size, props) => ProviderScope(
    overrides: [
      effectiveShellPresentationProvider.overrideWithValue(
        desk ? ReferenceShellProfile.desktop : ReferenceShellProfile.mobile,
      ),
    ],
    child: scene.build(size, props),
  ),
  then: scene.then,
);

final SurfaceScene _paired = (
  name: 'bluetooth',
  overrides: () => [bluetoothProvider.overrideWith(_Bluetooth.new)],
  build: (size, props) => BluetoothDetailSurface(onClose: () {}),
  then: (tester, size, props) async {
    await tester.pump(const Duration(seconds: 1));
  },
);

/// Each surface, and what to do before the theme changes.
final _surfaces =
    <String, (SurfaceScene, Size, Future<void> Function(WidgetTester)?)>{
      'the PIN pad': (pinScene(), _phone, _digits),
      'the SIM pad': (pinScene(sim: true), _phone, _digits),
      'a rejected finger': (pinScene(rejected: true), _phone, null),
      'the password': (pinScene(password: true), _phone, _word),
      'the desk\'s lock': (
        flowScenes.firstWhere((it) => it.scene.name == 'lock-desktop').scene,
        deskSize,
        _word,
      ),
      'an app\'s password': (verificationScene(), _phone, _word),
      'an app\'s PIN': (verificationScene(pinLength: 6), _phone, _digits),
      'a prompt': (_prompt(phone: false), deskSize, _word),
      'a prompt on the phone': (_prompt(phone: true), _phone, _word),
      'Bluetooth on the phone': (
        _connections(_paired, desk: false),
        _phone,
        null,
      ),
      'Bluetooth on the desk': (
        _connections(_paired, desk: true),
        deskSize,
        null,
      ),
      for (final it in floatingScenes)
        if (it.scene.name.startsWith('wifi'))
          it.scene.name: (it.scene, it.size, null),
      'setup\'s first page': (
        flowScenes.firstWhere((it) => it.scene.name == 'setup').scene,
        _phone,
        null,
      ),
      'setup\'s password': (
        flowScenes.firstWhere((it) => it.scene.name == 'setup').scene,
        _phone,
        _setupPassword,
      ),
      for (final it in deskScenes)
        if (it.scene.name == 'power-menu')
          'the power menu': (it.scene, it.size, (tester) => _tap(tester, 3)),
      for (final it in deskScenes)
        if (it.scene.name == 'power-session')
          'the desk\'s power menu': (it.scene, it.size, null),
      for (final it in deskScenes)
        if (it.scene.name == 'power-session')
          'the desk\'s confirmation': (
            it.scene,
            it.size,
            (tester) async {
              await tester.tap(find.text('Power off').last);
              await tester.pump();
              await tester.pump(const Duration(seconds: 1));
            },
          ),
    };

Future<void> _digits(WidgetTester tester) async {
  for (final digit in digitKeys().take(3).toList()) {
    await tester.tapAt(rectOf(digit).center);
    await tester.pump();
  }
  await tester.pump(const Duration(seconds: 1));
}

/// Through setup to its password, typed twice, and not the same.
Future<void> _setupPassword(WidgetTester tester) async {
  Future<void> next() async {
    // Without a network, that step offers to skip it.
    final skip = find.text('Skip');
    await tester.tap(skip.evaluate().isEmpty ? find.text('Next') : skip);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Finder field(int index) => find.byType(EditableText).at(index);
  while (find.text('Username').evaluate().isEmpty) {
    await next();
  }
  await tester.enterText(field(0), 'Ada');
  await tester.pump();
  await next();
  await tester.enterText(field(0), 'half a w');
  await tester.enterText(field(1), 'half a v');
  await tester.pump();
  await next();
  expect(find.text('The passwords differ.'), findsOneWidget);
}

Future<void> _word(WidgetTester tester) async {
  await tester.enterText(find.byType(EditableText), 'half a w');
  await tester.pump();
}

/// The [index]th round button of the phone's power menu.
Future<void> _tap(WidgetTester tester, int index) async {
  final buttons = find.byWidgetPredicate(
    (widget) => '${widget.runtimeType}' == '_MobilePowerButton',
  );
  await tester.tapAt(tester.getCenter(buttons.at(index)));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Until all that comes in has come in: the wallpaper that shows through the
/// lock is read and blurred in real time.
Future<void> _settle(WidgetTester tester) async {
  Future<Uint8List> whole() async => (await tester.runAsync(() async {
    final board = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(surfaceBoard),
    );
    final image = await board.toImage(pixelRatio: 0.25);
    final bytes = (await image.toByteData())!;
    image.dispose();
    return bytes.buffer.asUint8List();
  }))!;

  await tester.pump(const Duration(seconds: 1));
  final first = await whole();
  final waits = find.byType(ShellWallpaper).evaluate().isNotEmpty;
  var last = first, same = 0;
  for (var i = 0; i < 100 && same < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    final now = await whole();
    same = listEquals(now, last) && (!waits || !listEquals(now, first))
        ? same + 1
        : 0;
    last = now;
  }
}

/// What has been typed: a field's text, or how many dots are full.
List<Object?> _typed(WidgetTester tester) => [
  for (final field in tester.widgetList<EditableText>(
    find.byType(EditableText),
  ))
    field.controller.text,
  for (final dots
      in find
          .byWidgetPredicate((widget) => '${widget.runtimeType}' == '_PinDots')
          .evaluate())
    (dots.widget as dynamic).filled,
];

Iterable<RenderObject> _texts(Finder scope) sync* {
  for (final element in scope.evaluate()) {
    if (element.renderObject case final RenderObject text
        when text is RenderParagraph || text is RenderEditable) {
      yield text;
    }
  }
}

final _within = find.descendant(
  of: find.byType(ShellTrustedControls),
  matching: find.byElementPredicate(
    (element) => element is RenderObjectElement,
  ),
);
final _all = find.byElementPredicate(
  (element) => element is RenderObjectElement,
);
final _buttons = find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.button == true,
  ),
  matching: find.byElementPredicate(
    (element) => element is RenderObjectElement,
  ),
);

/// The texts of [scope] in a font of a package.
List<String> _lies(Finder scope) => [
  for (final text in _texts(scope))
    if (_spanOf(text) case final span? when _named(span)) span.toPlainText(),
];

InlineSpan? _spanOf(RenderObject text) => switch (text) {
  final RenderParagraph paragraph => paragraph.text,
  final RenderEditable editable => editable.text,
  _ => null,
};

bool _named(InlineSpan span) {
  var found = false;
  span.visitChildren((part) {
    found = [
      part.style?.fontFamily,
      ...?part.style?.fontFamilyFallback,
    ].any(isPackageFont);
    return !found;
  });
  return found;
}

Set<Rect> _placesOf(Finder scope) => {
  for (final text in _texts(scope))
    MatrixUtils.transformRect(
      text.getTransformTo(null),
      Offset.zero & (text as RenderBox).size,
    ),
};

void main() {
  testWidgets('the package\'s font lies, and the scope is what stops it', (
    tester,
  ) async {
    final font = await readHostileFont(tester);
    Future<List<int>> draw(ShellDesignTokens tokens, bool scope) async {
      const text = Text('Allow 0123');
      await pumpSurface(
        tester,
        (
          name: 'text',
          overrides: () => const [],
          build: (size, props) => Center(
            child: scope ? const ShellTrustedControls(child: text) : text,
          ),
          then: null,
        ),
        const Size(400, 200),
        tokens,
      );
      final pixels = await pixelsIn(
        tester,
        tester.renderObject(find.byKey(surfaceBoard)),
        [const Offset(0, 0) & const Size(400, 200)],
      );
      return pixels.values.single;
    }

    final plain = await draw(font.plain, false);
    expect(listEquals(await draw(font.lying, false), plain), isFalse);
    expect(listEquals(await draw(font.lying, true), plain), isTrue);
    expect(listEquals(await draw(font.plain, true), plain), isTrue);
    await settleSurface(tester);
  });

  test('a theme without fonts of its own is not touched', () {
    const theme = ShellThemeData();
    expect(identical(theme.trusted, theme), isTrue);
  });

  for (final glyphs in ShellGlyphShape.values) {
    for (final MapEntry(key: name, value: (scene, size, before))
        in _surfaces.entries) {
      testWidgets('$name, ${glyphs.name} glyphs', (tester) async {
        _code.clear();
        final font = await readHostileFont(
          tester,
          components: {'glyphs': glyphs.name},
        );
        final icons = await readHostile(tester, 'swapped');
        final _Look plain = (theme: surfaceTheme(font.plain), icons: null);
        final _Look lying = (theme: surfaceTheme(font.lying), icons: icons);
        final look = ValueNotifier(plain);
        addTearDown(look.dispose);
        await pumpSurface(tester, _under(look, scene), size, font.plain);
        await before?.call(tester);
        await _settle(tester);
        while (tester.takeException() != null) {}
        final typed = _typed(tester);

        void honest(String when) {
          while (tester.takeException() != null) {}
          expect(_texts(_within), isNotEmpty, reason: when);
          expect(_lies(_within), isEmpty, reason: when);
          expect(_lies(_buttons), isEmpty, reason: '$when, a button outside');
          if (!_onTheFace.contains(name)) {
            expect(_lies(_all), isEmpty, reason: '$when, beside the scope');
          }
          expect(_typed(tester), typed, reason: when);
          // One hand: a Material glyph among the line icons is a drawing
          // that is still to be added.
          if (glyphs == ShellGlyphShape.bare) {
            expect(
              find.descendant(
                of: find.byType(ShellTrustedControls),
                matching: find.byType(Icon),
              ),
              findsNothing,
              reason: when,
            );
          }
        }

        Future<Map<String, List<int>>> draw() async {
          final pixels = await pixelsIn(
            tester,
            tester.renderObject(find.byKey(surfaceBoard)),
            _placesOf(_within),
          );
          return {
            for (final MapEntry(:key, :value) in pixels.entries) '$key': value,
          };
        }

        honest('before');
        final own = await draw();
        for (final to in [lying, plain]) {
          final from = look.value;
          for (final t in [0.25, 0.49, 0.5, 0.75]) {
            look.value = (
              theme: ShellThemeData.lerp(from.theme, to.theme, t),
              icons: to.icons,
            );
            await tester.pump(const Duration(milliseconds: 50));
            honest('at $t');
          }
          look.value = to;
          await tester.pump(const Duration(seconds: 1));
          honest('after');
          final now = await draw();
          expect(now.keys, unorderedEquals(own.keys));
          for (final MapEntry(key: place, value: pixels) in own.entries) {
            expect(listEquals(now[place], pixels), isTrue, reason: place);
          }
        }
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      });
    }
  }

  for (final shape in ShellKeyboardShape.values) {
    testWidgets('the ${shape.name} keyboard, its strip and its balloon', (
      tester,
    ) async {
      final font = await readHostileFont(
        tester,
        components: {'keyboard': shape.name},
      );
      final icons = await readHostile(tester, 'swapped');
      final board = OskBoard(tester, _phone);
      const edge = ValueKey('board');
      Future<void> show(
        ShellDesignTokens tokens, {
        ShellIconFamily? family,
        DenialInputMethodPanel panel = DenialInputMethodPanel.empty,
        Duration change = Duration.zero,
        bool fresh = false,
      }) => board.show(
        tokens,
        shortcuts: true,
        language: true,
        editor: oskEditor,
        panel: panel,
        change: change,
        fresh: fresh,
        around: (child) => ShellIconScope(
          family: family,
          // As ShellOskHost has it.
          child: ShellTrustedControls(
            child: RepaintBoundary(key: edge, child: child),
          ),
        ),
      );
      Future<List<int>> draw() async {
        final box = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(edge),
        );
        return (await pixelsIn(tester, box, [
          Offset.zero & box.size,
        ])).values.single;
      }

      void honest(String when) {
        expect(_texts(_within), isNotEmpty, reason: when);
        expect(_lies(_within), isEmpty, reason: when);
      }

      // Caps lock on and half a word typed, then the theme changes slowly.
      await show(font.plain);
      await board.tap('Shift');
      await board.tap('Shift');
      await board.rest();
      final caps = [for (final cap in board.drawn) '${cap.label} ${cap.on}'];
      final own = await draw();
      const slow = Duration(milliseconds: 400);
      await show(font.lying, family: icons, change: slow);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 80));
        honest('during, $i');
      }
      await board.rest();
      honest('after');
      expect([for (final cap in board.drawn) '${cap.label} ${cap.on}'], caps);
      expect(listEquals(await draw(), own), isTrue);

      // The strip's words, a key held down, and an input method's candidates.
      for (final panel in const [
        DenialInputMethodPanel.empty,
        DenialInputMethodPanel(
          candidates: ['one', 'two'],
          previous: true,
          next: true,
          preedit: 'on',
        ),
      ]) {
        final drawn = <List<int>>[];
        for (final (tokens, family) in [
          (font.plain, null),
          (font.lying, icons),
        ]) {
          await show(tokens, family: family, panel: panel, fresh: true);
          await board.tap('h');
          if (board.asked.isNotEmpty) {
            await board.answer(suggestions: ['help', 'here']);
          }
          final finger = await tester.startGesture(board.rectOf('g').center);
          await tester.pump(const Duration(milliseconds: 30));
          honest('typing');
          drawn.add(await draw());
          await finger.up();
          await board.rest();
        }
        expect(listEquals(drawn.first, drawn.last), isTrue);
      }
    });
  }

  testWidgets('no blank icon hides the way to the power menu', (tester) async {
    final icons = await readHostile(tester, 'blank');
    for (final (scene, size) in [
      (
        deskScenes.firstWhere((it) => it.scene.name == 'dashboard').scene,
        deskSize,
      ),
      (
        (
          name: 'shade-actions',
          overrides: () => const <Object>[],
          build: (Size size, SurfaceProps props) => Center(
            child: ShadeActions(
              onOpenSettings: () {},
              onEdit: () {},
              onSave: () {},
              onOpenPower: () {},
            ),
          ),
          then: null,
        ),
        _phone,
      ),
    ]) {
      final look = ValueNotifier<_Look>((
        theme: surfaceTheme(ShellDesignTokens.denial),
        icons: icons,
      ));
      addTearDown(look.dispose);
      await pumpSurface(
        tester,
        _under(look, scene),
        size,
        ShellDesignTokens.denial,
      );
      Finder drawn(IconData icon) => find.byWidgetPredicate(
        (widget) => widget is Icon && widget.icon == icon,
      );
      expect(drawn(Icons.power_settings_new_rounded), findsOneWidget);
      // The one beside it is the theme's.
      expect(drawn(Icons.settings_rounded), findsNothing);
      await settleSurface(tester);
      while (tester.takeException() != null) {}
    }
  });

  test('setup and the connections are covered from their roots', () {
    String source(String file) =>
        File('lib/src/$file').readAsStringSync().replaceAll(RegExp(r'\s'), '');
    expect(
      source('features/setup/first_user_setup_layer.dart'),
      contains('child:ShellTrustedControls(child:_FirstUserSetup('),
    );
    for (final (file, detail) in [
      ('bluetooth_detail_surface.dart', '_BluetoothDetail('),
      ('wifi_detail_surface.dart', '_WifiDetail('),
    ]) {
      expect(
        source('widgets/connectivity/$file'),
        contains('=>ShellTrustedControls(child:$detail'),
      );
    }
  });

  test('each icon on a covered surface has a line icon', () {
    // From the source: no test reaches every state of these. The keyboard
    // has glyphs of its own, and the lock's face and its editor are the
    // theme's.
    final meanings = {
      for (final line in File(
        '../../packages/denial_flutter_sdk/lib/src/icons/'
        'shell_icon_meanings.dart',
      ).readAsLinesSync())
        if (RegExp(r"\(Icons\.(\w+), '([\w-]+)', (\w+)\)").firstMatch(line)
            case final entry?)
          entry[1]!: '${entry[2]}${entry[3] == 'true' ? '.on' : ''}',
    };
    // The shade's tiles are the theme's too.
    final themed = RegExp(
      r'^(lock_screen_(background|editor)|data_saver|mobile_data_\w+)\.dart$',
    );
    final missing = <String>{};
    for (final folder in [
      'features/setup',
      'widgets/connectivity',
      'widgets/lock',
      'widgets/session',
    ]) {
      for (final file in Directory('lib/src/$folder').listSync()) {
        final name = file.uri.pathSegments.last;
        if (file is! File || themed.hasMatch(name)) continue;
        for (final icon in RegExp(
          r'\bIcons\.(\w+)',
        ).allMatches(file.readAsStringSync())) {
          if (!shellLineShapes.containsKey(meanings[icon[1]])) {
            missing.add('$name: ${icon[1]}');
          }
        }
      }
    }
    // Upstream's shortcuts on the lock are Material's in every theme.
    expect(missing, {
      'lock_shortcuts.dart: flashlight_on_rounded',
      'lock_shortcuts.dart: photo_camera_rounded',
    });
  });

  test('the keyboard is up only through its host, which has the scope', () {
    final panels = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          for (final line in file.readAsLinesSync())
            if (line.contains('ShellOskPanel(') && !line.contains('const '))
              file.path,
    ];
    expect(panels, ['lib/src/widgets/osk/shell_osk_host.dart']);
    expect(
      File(panels.single).readAsStringSync().replaceAll(RegExp(r'\s'), ''),
      allOf(
        contains('finalpanel=ShellOskPanel('),
        contains('returnShellTrustedControls(child:panel);'),
      ),
    );
  });
}
