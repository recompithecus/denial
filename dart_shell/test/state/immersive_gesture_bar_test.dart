import 'package:denial_desktop/src/state/immersive_gesture_bar.dart';
import 'package:denial_desktop/src/state/reference_input_layout_coordinator.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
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

  InputLayoutSnapshot publish({required bool gestureBarHidden}) {
    final bridge = _RecordingBridge();
    ReferenceInputLayoutCoordinator(bridge).publish(
      state: _state(fullscreen: true),
      viewSize: view,
      interactions: const ShellInteractionSnapshot.empty(),
      gestureBarHidden: gestureBarHidden,
    );
    return bridge.published.single;
  }

  test('a hidden pill leaves the bottom and the sides to the app', () {
    final hidden = publish(gestureBarHidden: true);
    // No shell region at all: the pill's and the keyboard swipe's areas go
    // to the app, as does the status bar's.
    expect(hidden.shellRegions, isEmpty);
    expect(hidden.windows.single.rect, Offset.zero & view);
    // Only a swipe inward from the top or the bottom edge reaches the
    // shell; Back is off, as on Android while its bars are hidden.
    expect(
      {for (final region in hidden.edgeSwipeRegions) region.edge: region.rect},
      {
        InputEdge.top: ReferenceShellMetrics.statusRect(view),
        InputEdge.bottom: const Rect.fromLTWH(0, 876, 400, 24),
      },
    );
  });

  test('a revealed pill takes its swipes and Back again', () {
    final revealed = publish(gestureBarHidden: false);
    expect(revealed.shellRegions, [
      ReferenceShellMetrics.gestureRect(view),
      ReferenceShellMetrics.edgePanelGestureRect(view),
    ]);
    expect(revealed.edgeSwipeRegions.map((region) => region.edge).toSet(), {
      InputEdge.left,
      InputEdge.right,
      InputEdge.top,
    });
  });

  group('immersiveGestureBarProvider', () {
    late _Shell shell;
    late ProviderContainer container;

    void start(ReferenceShellState state) {
      shell = _Shell(state);
      container = ProviderContainer(
        overrides: [referenceShellProvider.overrideWith(() => shell)],
      );
      // Keep it alive, as the shell's widgets do.
      container.listen(immersiveGestureBarProvider, (_, _) {});
    }

    ImmersiveGestureBar bar() => container.read(immersiveGestureBarProvider);
    ImmersiveGestureBarController controller() =>
        container.read(immersiveGestureBarProvider.notifier);

    tearDown(() => container.dispose());

    test('is off unless a full-screen app is in front with no keyboard', () {
      start(_state(fullscreen: false));
      expect(bar(), ImmersiveGestureBar.off);
      controller().reveal();
      expect(bar(), ImmersiveGestureBar.off);

      shell.set(_state(fullscreen: true));
      expect(bar(), ImmersiveGestureBar.hidden);
      shell.set(_state(fullscreen: true).copyWith(edgePanelVisible: true));
      expect(bar(), ImmersiveGestureBar.off);
      shell.set(_state(fullscreen: true).copyWith(overviewVisible: true));
      expect(bar(), ImmersiveGestureBar.off);
      shell.set(_state(fullscreen: true).copyWith(lockLayerVisible: true));
      expect(bar(), ImmersiveGestureBar.off);
    });

    test('a reveal lasts 2.25 s, and while a finger holds the pill', () {
      fakeAsync((async) {
        start(_state(fullscreen: true));
        controller().reveal();
        expect(bar(), ImmersiveGestureBar.revealed);
        async.elapse(const Duration(milliseconds: 2249));
        expect(bar(), ImmersiveGestureBar.revealed);
        async.elapse(const Duration(milliseconds: 1));
        expect(bar(), ImmersiveGestureBar.hidden);

        controller().reveal();
        async.elapse(const Duration(seconds: 1));
        controller().hold();
        async.elapse(const Duration(seconds: 10));
        expect(bar(), ImmersiveGestureBar.revealed);
        // Lifting the finger starts the timeout over.
        controller().release();
        async.elapse(const Duration(milliseconds: 2249));
        expect(bar(), ImmersiveGestureBar.revealed);
        async.elapse(const Duration(milliseconds: 1));
        expect(bar(), ImmersiveGestureBar.hidden);
      });
    });

    test('leaving full screen ends a reveal', () {
      fakeAsync((async) {
        start(_state(fullscreen: true));
        controller().reveal();
        shell.set(_state(fullscreen: false));
        expect(bar(), ImmersiveGestureBar.off);
        shell.set(_state(fullscreen: true));
        expect(bar(), ImmersiveGestureBar.hidden);
        async.elapse(const Duration(seconds: 3));
        expect(bar(), ImmersiveGestureBar.hidden);
      });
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

  void set(ReferenceShellState next) => state = next;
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
