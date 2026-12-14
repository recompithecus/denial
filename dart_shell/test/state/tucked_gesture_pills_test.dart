import 'package:denial_desktop/src/state/reference_input_layout_coordinator.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const view = Size(400, 900);

  Set<InputEdge> edges(ReferenceShellState state) {
    final bridge = _RecordingBridge();
    ReferenceInputLayoutCoordinator(bridge).publish(
      state: state,
      viewSize: view,
      interactions: const ShellInteractionSnapshot.empty(),
    );
    return {
      for (final region in bridge.published.single.edgeSwipeRegions)
        region.edge,
    };
  }

  test('Back is off while the pills are tucked over a full-screen app', () {
    final tucked = _state(fullscreen: true);
    expect(tucked.gesturePillsTucked, isTrue);
    // Only a pull down from the top or a swipe up from the bottom reaches
    // the shell; the side edges stay the app's.
    expect(edges(tucked), {InputEdge.top, InputEdge.bottom});

    final revealed = tucked.copyWith(gesturePillsRevealed: true);
    expect(edges(revealed), {InputEdge.left, InputEdge.right, InputEdge.top});
    expect(edges(_state(fullscreen: false)), {InputEdge.left, InputEdge.right});
  });

  test('revealed pills tuck away again after 2.25 s', () {
    fakeAsync((async) {
      final shell = _Shell(_state(fullscreen: true));
      final container = ProviderContainer(
        overrides: [referenceShellProvider.overrideWith(() => shell)],
      );
      addTearDown(container.dispose);
      container.listen(referenceShellProvider, (_, _) {});
      ReferenceShellState state() => container.read(referenceShellProvider);

      container.read(referenceShellProvider.notifier).revealGesturePills();
      expect(state().gesturePillsTucked, isFalse);
      async.elapse(const Duration(milliseconds: 2249));
      expect(state().gesturePillsTucked, isFalse);
      async.elapse(const Duration(milliseconds: 1));
      expect(state().gesturePillsTucked, isTrue);
    });
  });
}

ReferenceShellState _state({required bool fullscreen}) =>
    ReferenceShellState.initial(
      ShellState(
        windows: [_window(fullscreen: fullscreen)],
        windowSnapshotSequence: 1,
        locked: false,
        foregroundObjectId: 3,
      ),
    );

class _Shell extends ReferenceShellController {
  _Shell(this._initial);

  final ReferenceShellState _initial;

  @override
  ReferenceShellState build() => _initial;
}

DenialWindow _window({required bool fullscreen}) => DenialWindow(
  objectId: 3,
  objectKind: 'xdg',
  surfaceId: 3,
  windowId: 3,
  textureId: 3,
  title: 'video',
  appId: 'video',
  width: 400,
  height: 900,
  surfaceX: 0,
  surfaceY: 0,
  surfaceWidth: 400,
  surfaceHeight: 900,
  textureSourceX: 0,
  textureSourceY: 0,
  textureSourceWidth: 400,
  textureSourceHeight: 900,
  geometryX: 0,
  geometryY: 0,
  geometryWidth: 400,
  geometryHeight: 900,
  monitorId: 1,
  transform: 0,
  scale120: 120,
  contentX: 0,
  contentY: 0,
  contentWidth: 400,
  contentHeight: 900,
  contentKind: DenialWindowContentKind.surfaceTree,
  fullscreen: fullscreen,
);

class _RecordingBridge extends DenialBridge {
  final published = <InputLayoutSnapshot>[];

  @override
  bool publishInputLayout(InputLayoutSnapshot snapshot) {
    published.add(snapshot);
    return true;
  }
}
