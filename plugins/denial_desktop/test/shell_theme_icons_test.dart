// A theme's icons in the shell: they come and go with the theme, in the frame
// it does, and leave nothing behind.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/core/shell_themes.dart';
import 'package:denial_desktop/src/widgets/shade/status_glyphs.dart';
import 'package:denial_flutter_sdk/controls.dart' show WifiStatusIcon;
import 'package:denial_flutter_sdk/environment.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

class _Settings extends ShellSettingsController {
  @override
  ShellSettings build() => const ShellSettings();

  void pick(String theme) => state = state.copyWith(
    appearance: state.appearance.copyWith(theme: theme),
  );
}

const _board = ValueKey('board');

/// What the shell drew in each frame: the theme's radius, and how many of its
/// icons were Denial's own.
final _frames = <(double, bool)>[];

/// As DenialShell installs a theme.
class _Shell extends ConsumerWidget {
  const _Shell();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShellIconScope(
    family: ref.watch(shellThemeFileProvider).icons,
    child: AnimatedShellTheme(
      data: ShellThemeData(tokens: watchShellDesignTokens(ref)),
      duration: Duration.zero,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: _board,
            child: Builder(
              builder: (context) {
                const ink = Color(0xffffffff);
                _frames.add((
                  context.shellTheme.panelRadius,
                  ShellIconScope.of(context) == null,
                ));
                return const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ShellIcon(Icons.close_rounded, size: 24, color: ink),
                    ShellIcon(Icons.push_pin_rounded, size: 18, color: ink),
                    // A round button gives its icon a larger box.
                    SizedBox.square(
                      dimension: 40,
                      child: ShellIcon(
                        Icons.settings_rounded,
                        size: 20,
                        color: ink,
                      ),
                    ),
                    WifiStatusIcon(active: true, strength: 100),
                    SignalGlyph(level: 2, color: ink),
                    WifiGlyph(active: true, level: 2, color: ink),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  late Directory data;
  setUp(() {
    data = Directory.systemTemp.createTempSync('theme-icons-');
    _frames.clear();
  });
  tearDown(() => data.deleteSync(recursive: true));

  String package(String id) => '${data.path}/denial/themes/$id';

  /// A theme whose every icon is a disc, made whole and renamed into place.
  void install(String id, double radius, {int icons = 1000}) {
    final made = '${data.path}/made-$id';
    void write(String name, String text) => File('$made/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    write(
      'theme.json',
      jsonEncode({
        'format': 1,
        'id': id,
        'icons': {'stroke': 1.75},
        'shell': {
          'radii': {'panel': radius},
        },
      }),
    );
    for (final MapEntry(key: name, value: paired)
        in ShellIconMeanings.shell.entries.take(icons)) {
      for (final file in [name, if (paired) '$name.on']) {
        write(
          'icons/$file.svg',
          '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="8"/></svg>',
        );
      }
    }
    Directory(package(id)).parent.createSync(recursive: true);
    Directory(made).renameSync(package(id));
  }

  testWidgets('icons come and go with their theme', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          startupEnvironmentProvider.overrideWithValue(
            StartupEnvironment({
              'HOME': data.path,
              'XDG_DATA_HOME': data.path,
              'XDG_DATA_DIRS': '${data.path}/system',
            }),
          ),
          shellSettingsProvider.overrideWith(_Settings.new),
        ],
        child: const _Shell(),
      ),
    );
    final settings = ProviderScope.containerOf(
      tester.element(find.byType(_Shell)),
    ).read(shellSettingsProvider.notifier) as _Settings;

    Future<Uint8List> pixels() async {
      final board = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(_board),
      );
      return (await tester.runAsync(
        () async =>
            (await (await board.toImage(pixelRatio: 2))
                    .toByteData(format: ui.ImageByteFormat.rawRgba))!
                .buffer
                .asUint8List(),
      ))!;
    }

    Future<void> until(bool Function() ready) async {
      for (var tries = 0; tries < 500; tries++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 60));
        if (ready()) return;
      }
      fail('it never came: $_frames');
    }

    int own() => find.byType(Icon).evaluate().length;
    final before = await pixels();
    expect(own(), 4);

    // Picked before it is there, then installed: one step, all of it.
    settings.pick('discs');
    install('discs', 11);
    await until(() => own() == 0);
    expect(_frames, [(ShellRadii.panel, true), (11, false)]);
    final themed = await pixels();
    expect(themed, isNot(before));

    // From one theme to the next, never Denial's icons between them.
    install('others', 12);
    _frames.clear();
    settings.pick('others');
    await until(() => _frames.isNotEmpty);
    expect(_frames, [(12, false)]);

    // A bad edit leaves that one icon out, and half a pair both.
    File('${package('others')}/icons/close.svg').writeAsStringSync('<svg>');
    await until(() => own() == 1);
    File('${package('others')}/icons/pin.on.svg').deleteSync();
    await until(() => own() == 2);

    // Too few are none, and the rest of the theme stays.
    install('few', 13, icons: 100);
    settings.pick('few');
    await until(() => own() == 4);
    expect(_frames.last, (13, true));

    settings.pick('denial');
    await until(() => _frames.last.$1 == ShellRadii.panel);
    expect(await pixels(), before);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  });
}
