// Every control someone unlocks, types or connects with that can be on, drawn
// on and off under theme packages that take as much from it as a file may:
// the two never look the same. A Ctrl nobody sees is on sends the next letter
// of a password as a shortcut. The picked accent is in fills_test.dart.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/connectivity/bluetooth_detail_surface.dart';
import 'package:denial_desktop/src/widgets/connectivity/wifi_detail_surface.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/desk_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/osk_board.dart';
import 'support/protected_scenes.dart';
import 'support/surface_scenes.dart';

typedef _Look = ({int width, List<Color> pixels});

/// What is drawn in [rect] of the screen.
Future<_Look> _look(WidgetTester tester, Rect rect) async {
  final board = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(surfaceBoard),
  );
  final at = rect.shift(-board.localToGlobal(Offset.zero));
  return (await tester.runAsync(() async {
    final image = await board.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final left = at.left.ceil(), right = at.right.floor();
    final pixels = [
      for (var y = at.top.ceil(); y < at.bottom.floor(); y++)
        for (var x = left; x < right; x++)
          Color.fromARGB(
            255,
            bytes.getUint8((y * image.width + x) * 4),
            bytes.getUint8((y * image.width + x) * 4 + 1),
            bytes.getUint8((y * image.width + x) * 4 + 2),
          ),
    ];
    image.dispose();
    return (width: right - left, pixels: pixels);
  }))!;
}

/// Whether enough of [one] is another colour in [other] to be seen, in tone
/// or in hue: the strokes of a small word are, and a fill of the theme's own
/// 1.14:1 away.
bool _differ(_Look one, _Look other) {
  expect(one.width, other.width);
  expect(one.pixels, isNotEmpty);
  var seen = 0;
  for (var at = 0; at < one.pixels.length && at < other.pixels.length; at++) {
    final a = one.pixels[at], b = other.pixels[at];
    if ((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs() >= 0.2 ||
        shellContrast(a, b) >= 1.13) {
      seen++;
    }
  }
  return seen >= 12;
}

Rect _rectOf(Finder finder) => drawnRect(finder.evaluate().first);

Widget _under(Color? accent, Widget child) => Builder(
  builder: (context) => ShellTheme(
    data: accent == null
        ? context.shellTheme
        : context.shellTheme.copyWith(accent: accent),
    child: child,
  ),
);

/// Wi-Fi or Bluetooth, [on] and with its first one [joined].
SurfaceScene _connections({
  required bool wifi,
  required bool desk,
  bool on = true,
  bool joined = true,
}) => (
  name: 'connections',
  overrides: () => [
    if (wifi)
      networkConnectivityProvider.overrideWith(
        () => SceneWifi(on: on, joined: joined),
      )
    else
      bluetoothProvider.overrideWith(
        () => SceneBluetooth(on: on, joined: joined),
      ),
  ],
  then: null,
  build: (size, props) => ProviderScope(
    overrides: [
      effectiveShellPresentationProvider.overrideWithValue(
        desk ? ReferenceShellProfile.desktop : ReferenceShellProfile.mobile,
      ),
    ],
    child: wifi
        ? WifiDetailSurface(onClose: () {}, quickSettings: !desk)
        : BluetoothDetailSurface(onClose: () {}),
  ),
);

/// The fill and the icon in front of [name], without the words, which differ
/// by themselves.
Rect _head(String name) {
  final words = _rectOf(find.text(name));
  return Rect.fromLTRB(
    words.left - 40,
    words.top,
    words.left - 3,
    words.bottom + 8,
  );
}

void main() {
  setUpAll(() async {
    final font = File(
      '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/'
      'RobotoFlex.ttf',
    );
    await ui.loadFontFromList(font.readAsBytesSync(), fontFamily: 'Real');
  });

  for (final shape in ShellKeyboardShape.values) {
    testWidgets('the keys of the ${shape.name} keyboard', (tester) async {
      final board = OskBoard(tester, protectedPhone);
      final faults = <String>[];
      for (final MapEntry(key: package, value: (section, accent))
          in protectedPackages.entries) {
        final tokens = tokensOf({
          ...section,
          'fontFamily': 'Real',
          'components': {'keyboard': shape.name},
        });
        await board.show(
          tokens,
          colors: tokens.colors.dark,
          split: false,
          shortcuts: true,
          language: true,
          fresh: true,
          editor: oskEditor,
          around: (child) => _under(
            accent,
            ShellTrustedControls(
              child: Builder(
                builder: (context) => RepaintBoundary(
                  key: surfaceBoard,
                  child: ColoredBox(
                    color: context.shellColors.panelBackground,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
        await board.rest();
        Future<_Look> look(String key) => _look(tester, board.rectOf(key));
        IconData? icon(String key) => tester
            .widgetList<ShellBuiltInIcon>(
              find.descendant(
                of: find.byElementPredicate(
                  (element) =>
                      element ==
                      board.drawn.firstWhere((cap) => cap.label == key).element,
                ),
                matching: find.byType(ShellBuiltInIcon),
              ),
            )
            .firstOrNull
            ?.icon;
        void check(String what, _Look one, _Look other) {
          if (!_differ(one, other)) faults.add('$package: $what');
        }

        final held = [
          for (final cap in board.drawn)
            if (const {'Control', 'Alt', 'Super'}.contains(cap.label))
              cap.label,
        ];
        expect(held, containsAll(['Control', 'Alt']));
        for (final key in held) {
          final off = await look(key);
          await board.tap(key);
          await board.rest();
          check('$key on and off', await look(key), off);
          await board.tap(key);
          await board.rest();
          expect(_differ(await look(key), off), isFalse, reason: '$key is off');
        }
        final off = await look('Shift');
        await board.tap('Shift');
        await board.rest();
        final once = await look('Shift');
        final arrow = icon('Shift');
        check('Shift on and off', once, off);
        await board.tap('Shift', after: const Duration(seconds: 3));
        await board.rest();
        await board.tap('Shift', after: const Duration(seconds: 3));
        await board.tap('Shift', after: const Duration(milliseconds: 100));
        await board.rest();
        final caps = await look('Caps lock');
        check('Caps Lock and off', caps, off);
        // Without the icon font each of Material's is the same box.
        if (arrow == null || arrow == icon('Caps lock')) {
          check('Caps Lock and Shift', caps, once);
        }
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  for (final MapEntry(key: package, value: (section, accent))
      in protectedPackages.entries) {
    testWidgets('the row of keys, a network and a device: $package', (
      tester,
    ) async {
      final tokens = tokensOf(section).withSurfaces(ShellSurfaces.opaque);
      final faults = <String>[];
      Future<_Look> show(
        SurfaceScene scene,
        Size size,
        Rect Function() where,
      ) async {
        await pumpSurface(
          tester,
          (
            name: scene.name,
            overrides: scene.overrides,
            then: scene.then,
            build: (size, props) => _under(accent, scene.build(size, props)),
          ),
          size,
          tokens,
          face: 'Real',
          colors: tokens.colors.dark,
        );
        await tester.pump(const Duration(seconds: 1));
        final look = await _look(tester, where());
        await settleSurface(tester);
        while (tester.takeException() != null) {}
        return look;
      }

      for (final shape in ShellKeyboardShape.values) {
        Future<_Look> toggle(bool shown) => show(
          keyboardScene(shape, shortcuts: shown),
          protectedPhone,
          () => Rect.fromCenter(
            center: _rectOf(find.bySemanticsLabel('Shortcut keys')).center,
            width: 44,
            height: 36,
          ),
        );
        if (!_differ(await toggle(true), await toggle(false))) {
          faults.add('the row of keys shown and not, ${shape.name}');
        }
      }
      for (final wifi in [true, false]) {
        final name = wifi ? 'Harbour' : 'Headphones';
        for (final desk in [true, false]) {
          Future<_Look> row(bool joined) => show(
            _connections(wifi: wifi, desk: desk, joined: joined),
            desk ? deskSize : protectedPhone,
            () => _head(name),
          );
          if (!_differ(await row(true), await row(false))) {
            faults.add('$name connected and not, ${desk ? 'desk' : 'phone'}');
          }
        }
        Future<_Look> radio(bool on) => show(
          _connections(wifi: wifi, desk: true, on: on),
          deskSize,
          () => _rectOf(
            find.byWidgetPredicate(
              (widget) =>
                  '${widget.runtimeType}' ==
                  (wifi ? '_WifiIconButton' : '_BluetoothIconButton'),
            ),
          ),
        );
        if (!_differ(await radio(true), await radio(false))) {
          faults.add('the radio of ${wifi ? 'Wi-Fi' : 'Bluetooth'}');
        }
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  testWidgets('the candidate a space types, in a theme of one weight', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      keyboardScene(
        ShellKeyboardShape.flat,
        candidates: const DenialInputMethodPanel(
          candidates: ['one', 'two'],
          cursor: 0,
          preedit: 'o',
        ),
      ),
      protectedPhone,
      tokensOf({
        'type': {'medium': 400, 'regular': 400},
      }),
    );
    int weight(String word) =>
        tester.widget<Text>(find.text(word)).style!.fontWeight!.value;
    expect(weight('one'), greaterThan(weight('two')));
    await settleSurface(tester);
  });
}
