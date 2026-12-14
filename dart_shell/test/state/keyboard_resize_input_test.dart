import 'package:denial_desktop/src/state/reference_input_layout_coordinator.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const view = Size(400, 900);
final keyboard = ReferenceShellMetrics.edgePanelHeight(view, shortcuts: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('touches reach a resized window at its own size, above the keys', () {
    final window = _window(height: view.height - keyboard, keyboardInset: true);
    final resized = _publish(window, keyboardResizeHeight: keyboard);
    expect(resized.rect, Rect.fromLTRB(0, 48, 400, view.height - keyboard));
    expect(resized.sourceRect.size, resized.rect.size);

    // Without the setting the same buffer is stretched to cover the stage,
    // as before, and the keys cover its bottom.
    final covered = _publish(window, keyboardResizeHeight: 0);
    expect(covered.rect.bottom, view.height - keyboard);
    expect(covered.sourceRect.height, lessThan(covered.rect.height));
  });
}

InputWindowRegion _publish(
  DenialWindow window, {
  required double keyboardResizeHeight,
}) {
  final bridge = _RecordingBridge();
  final state = ReferenceShellState.initial(
    ShellState(
      windows: [window],
      windowSnapshotSequence: 1,
      locked: false,
      foregroundObjectId: window.objectId,
    ),
  ).copyWith(edgePanelVisible: true);
  ReferenceInputLayoutCoordinator(bridge).publish(
    state: state,
    viewSize: view,
    interactions: const ShellInteractionSnapshot.empty(),
    keyboardResizeHeight: keyboardResizeHeight,
  );
  return bridge.published.single.windows.single;
}

/// A phone app window: a 48 lp status strip over its client content.
DenialWindow _window({required double height, bool keyboardInset = false}) {
  final width = view.width;
  return DenialWindow(
    objectId: 3,
    objectKind: 'xdg',
    surfaceId: 3,
    windowId: 3,
    textureId: 3,
    title: 'app',
    appId: 'app',
    width: width.round(),
    height: height.round(),
    surfaceX: 0,
    surfaceY: 0,
    surfaceWidth: width,
    surfaceHeight: height,
    textureSourceX: 0,
    textureSourceY: 0,
    textureSourceWidth: width,
    textureSourceHeight: height,
    geometryX: 0,
    geometryY: 48,
    geometryWidth: width,
    geometryHeight: height - 48,
    monitorId: 1,
    transform: 0,
    scale120: 120,
    contentX: 0,
    contentY: 48,
    contentWidth: width,
    contentHeight: height - 48,
    contentKind: DenialWindowContentKind.surfaceTree,
    keyboardInset: keyboardInset,
  );
}

class _RecordingBridge extends DenialBridge {
  final published = <InputLayoutSnapshot>[];

  @override
  bool publishInputLayout(InputLayoutSnapshot snapshot) {
    published.add(snapshot);
    return true;
  }
}
