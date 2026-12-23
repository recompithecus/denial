// A mounted shell theme follows `appearance.theme` and its theme file: what
// DenialShell reads (watchShellDesignTokens) under a real settings notifier
// and real files.
import 'dart:convert';
import 'dart:io';

import 'package:denial_desktop/src/core/shell_themes.dart';
import 'package:denial_flutter_sdk/environment.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The user's settings, without deniald.
class _Settings extends ShellSettingsController {
  @override
  ShellSettings build() => const ShellSettings();

  void use(ShellAppearanceSettings Function(ShellAppearanceSettings) change) =>
      state = state.copyWith(appearance: change(state.appearance));

  void pick(String theme) => use((now) => now.copyWith(theme: theme));
}

/// The part of DenialShell that installs the theme.
class _Themed extends ConsumerWidget {
  const _Themed();

  @override
  Widget build(BuildContext context, WidgetRef ref) => AnimatedShellTheme(
    data: ShellThemeData(tokens: watchShellDesignTokens(ref)),
    duration: Duration.zero,
    child: const _Panel(),
  );
}

/// A widget of the shell: its corners are the theme's.
class _Panel extends StatelessWidget {
  const _Panel();

  static final List<double> drawn = [];

  @override
  Widget build(BuildContext context) {
    drawn.add(context.shellTheme.panelRadius);
    return const SizedBox();
  }
}

const _compiled = ShellDesignTokens(
  id: 'quiet',
  radii: ShellRadiusScale(panel: 11),
);

void main() {
  late Directory data;
  late List<String> log;

  File file(String id) => File('${data.path}/denial/themes/$id.json');

  void write(String id, num panel) {
    final target = file(id)..parent.createSync(recursive: true);
    File('${target.path}.tmp')
      ..writeAsStringSync(
        jsonEncode({
          'format': 1,
          'id': id,
          'shell': {
            'radii': {'panel': panel},
          },
        }),
      )
      ..renameSync(target.path);
  }

  setUp(() {
    data = Directory.systemTemp.createTempSync('theme-live-');
    _Panel.drawn.clear();
    log = [];
  });
  tearDown(() => data.deleteSync(recursive: true));

  Future<_Settings> mount(WidgetTester tester) async {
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
        // As DefaultShellApp does: the catalog is scoped under the root.
        child: ProviderScope(
          overrides: [
            shellThemeCatalogProvider.overrideWithValue(
              ShellThemeCatalog(const [_compiled]),
            ),
          ],
          child: const _Themed(),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(_Themed)),
    );
    return container.read(shellSettingsProvider.notifier) as _Settings;
  }

  /// Lets the real file system and its events run until the panel draws
  /// [radius].
  Future<void> becomes(WidgetTester tester, double radius) async {
    for (var tries = 0; tries < 500; tries++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 60));
      if (_Panel.drawn.lastOrNull == radius) return;
    }
    fail('the panel drew ${_Panel.drawn}, never $radius');
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  testWidgets('the shell follows the setting and the file', (tester) async {
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message ?? '');
    addTearDown(() => debugPrint = print);
    final settings = await mount(tester);
    expect(_Panel.drawn, [ShellRadii.panel]);

    // Compiled, then a file of the same id, in a folder made just now.
    settings.pick('quiet');
    await becomes(tester, 11);
    write('quiet', 12);
    await becomes(tester, 12);

    // The same content again rebuilds nothing.
    final drawn = _Panel.drawn.length;
    write('quiet', 12);
    await settle(tester);
    settings.use((now) => now.copyWith(cursorSize: now.cursorSize + 1));
    await settle(tester);
    expect(_Panel.drawn, hasLength(drawn));

    // An edit, a bad edit, a good one, and the file's end.
    write('quiet', 13);
    await becomes(tester, 13);
    write('quiet', -1);
    await settle(tester);
    expect(_Panel.drawn.last, 13);
    write('quiet', 14);
    await becomes(tester, 14);
    file('quiet').deleteSync();
    await becomes(tester, 11);

    // From one file's look to another's, with none between.
    write('one', 21);
    write('two', 22);
    settings.pick('one');
    await becomes(tester, 21);
    _Panel.drawn.clear();
    settings.pick('two');
    await becomes(tester, 22);
    expect(_Panel.drawn, [22]);

    // `denial` is never a file.
    write('denial', 23);
    settings.pick('denial');
    await becomes(tester, ShellRadii.panel);
    await settle(tester);
    expect(_Panel.drawn.last, ShellRadii.panel);

    // Only the bad edit was worth a line, and an id nobody has is one more.
    expect(log, hasLength(1));
    expect(log.single, contains('refused'));
    settings.pick('nobody');
    for (var tries = 0; tries < 25 && log.length < 2; tries++) {
      await settle(tester);
    }
    expect(_Panel.drawn.last, ShellRadii.panel);
    expect(log, hasLength(2));
    expect(log.last, contains('"nobody"'));

    // Real watches and timers end with the shell.
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });
}
