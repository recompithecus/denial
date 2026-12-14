import 'package:denial_desktop/src/state/keyboard_resize.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:flutter/widgets.dart';
import 'package:test/test.dart';

const view = Size(400, 900);
final keyboard = ReferenceShellMetrics.edgePanelHeight(view, shortcuts: false);

void main() {
  test('a window resized for the keyboard leaves the keyboard its room', () {
    // Its previous, full-height buffer still covers the stage.
    expect(
      ReferenceShellMetrics.keyboardRoom(view, view, keyboardHeight: keyboard),
      0.0,
    );
    // At its new height it sits above the keys, at its own size.
    expect(
      ReferenceShellMetrics.keyboardRoom(
        Size(view.width, view.height - keyboard),
        view,
        keyboardHeight: keyboard,
      ),
      keyboard,
    );
    // Its buffer is scaled to the stage's width first.
    expect(
      ReferenceShellMetrics.keyboardRoom(
        Size(view.width * 2, (view.height - keyboard) * 2),
        view,
        keyboardHeight: keyboard,
      ),
      keyboard,
    );
    // It never claims more than the keyboard: a shorter window still covers.
    expect(
      ReferenceShellMetrics.keyboardRoom(
        const Size(400, 200),
        view,
        keyboardHeight: keyboard,
      ),
      keyboard,
    );
    expect(
      ReferenceShellMetrics.keyboardRoom(
        Size(view.width, view.height - keyboard),
        view,
        keyboardHeight: 0,
      ),
      0.0,
    );
  });

  test(
    'only windows deniald marks may be resized, and only with the setting',
    () {
      final marked = _window(height: view.height, keyboardInset: true);
      expect(
        keyboardResizeHeight(
          resizeApps: true,
          window: marked,
          viewSize: view,
          shortcuts: false,
        ),
        keyboard,
      );
      expect(
        keyboardResizeHeight(
          resizeApps: false,
          window: marked,
          viewSize: view,
          shortcuts: false,
        ),
        0.0,
      );
      expect(
        keyboardResizeHeight(
          resizeApps: true,
          window: _window(height: view.height),
          viewSize: view,
          shortcuts: false,
        ),
        0.0,
      );
    },
  );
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
