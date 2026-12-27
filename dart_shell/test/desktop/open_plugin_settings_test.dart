import 'package:denial_desktop/src/desktop/settings_application.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/settings_pages.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// A plugin names its page; the shell puts the shade away, brings a running
// Settings forward and starts Settings at the page, which a running one
// takes over. Nothing of that happens under the lock screen.

DenialWindow _window(int id, String appId) => DenialWindow(
  objectId: id,
  objectKind: 'root',
  surfaceId: id,
  windowId: id,
  textureId: id,
  title: appId,
  appId: appId,
  width: 100,
  height: 100,
  surfaceX: 0,
  surfaceY: 0,
  surfaceWidth: 100,
  surfaceHeight: 100,
  textureSourceX: 0,
  textureSourceY: 0,
  textureSourceWidth: 100,
  textureSourceHeight: 100,
  geometryX: 0,
  geometryY: 0,
  geometryWidth: 100,
  geometryHeight: 100,
  monitorId: 0,
  transform: 0,
  scale120: 120,
);

class _RecordingShell extends ReferenceShellController {
  _RecordingShell(this.steps, {this.windows = const [], this.locked = false});

  final List<String> steps;
  final List<DenialWindow> windows;
  final bool locked;

  @override
  ReferenceShellState build() => ReferenceShellState.initial(
    ShellState(windows: windows, windowSnapshotSequence: 0, locked: locked),
  );

  @override
  void closeQuickSettings({double releaseVelocity = 0}) =>
      steps.add('close shade');

  @override
  void focusWindow(DenialWindow window) => steps.add('focus ${window.appId}');
}

class _RecordingBridge extends DenialBridge {
  _RecordingBridge(this.steps);

  final List<String> steps;

  @override
  bool launchApplication(List<String> argv, {int? launchRequestId}) {
    steps.add(argv.join(' '));
    return true;
  }
}

/// What the shell does when a plugin opens its page.
Future<List<String>> _open(
  WidgetTester tester, {
  List<DenialWindow> windows = const [],
  bool locked = false,
  bool reference = true,
}) async {
  final steps = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        denialBridgeProvider.overrideWithValue(_RecordingBridge(steps)),
        referenceShellProvider.overrideWith(
          () => _RecordingShell(steps, windows: windows, locked: locked),
        ),
        if (reference)
          settingsPageOpenerProvider.overrideWithValue(openDenialSettingsPage),
      ],
      child: Consumer(
        builder: (context, ref, _) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openPluginSettingsPage(ref, 'test.page'),
        ),
      ),
    ),
  );
  await tester.tap(find.byType(GestureDetector));
  await tester.pumpWidget(const SizedBox.shrink());
  return steps;
}

void main() {
  const start = 'denial-settings --page=plugin:test.page';

  testWidgets('Settings starts at the page once the shade is away', (
    tester,
  ) async {
    expect(await _open(tester), ['close shade', start]);
  });

  testWidgets('a running Settings comes forward and gets the page', (
    tester,
  ) async {
    final windows = [_window(1, 'foot'), _window(2, denialSettingsApplication)];
    expect(await _open(tester, windows: windows), [
      'close shade',
      'focus $denialSettingsApplication',
      start,
    ]);
  });

  testWidgets('nothing opens under the lock screen', (tester) async {
    expect(await _open(tester, locked: true), isEmpty);
  });

  testWidgets('a shell with no opener of its own starts Settings', (
    tester,
  ) async {
    expect(await _open(tester, reference: false), [start]);
  });
}
