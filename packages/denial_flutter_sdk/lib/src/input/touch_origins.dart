import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';

/// Where each finger really went down.
///
/// Denial's Flutter makes a new path of a finger's touches, one point a frame,
/// and hands on the touch that begins it where the finger is by then: further
/// along the faster the swipe and the longer the frame. What decides by where a
/// gesture *starts* asks here. The touches come from the raw packets, before
/// they are changed.
abstract final class TouchOrigins {
  /// By pointer, the last few: one that is lifted may still be handed on.
  static final Map<int, Offset> _downs = <int, Offset>{};
  static const int _most = 16;

  /// Reads the downs of [packet], in the logical pixels events have.
  static void observePacket(ui.PointerDataPacket packet) {
    for (final data in packet.data) {
      if (data.change != ui.PointerChange.down) continue;
      final ratio = GestureBinding.instance.platformDispatcher
          .view(id: data.viewId)
          ?.devicePixelRatio;
      if (ratio == null) continue;
      _downs
        ..remove(data.pointerIdentifier)
        ..[data.pointerIdentifier] =
            Offset(data.physicalX, data.physicalY) / ratio;
      if (_downs.length > _most) _downs.remove(_downs.keys.first);
    }
  }

  /// Where the finger of [event] went down, as [PointerEvent.localPosition]
  /// is: in the coordinates of whoever is handed it. Null when that is not
  /// known: only a touch that is not changed is where its event says.
  static Offset? localOf(PointerDownEvent event) {
    final down = _downs[event.pointer];
    if (down != null) {
      return PointerEvent.transformPosition(event.transform, down);
    }
    final changed =
        event.kind == PointerDeviceKind.touch &&
        GestureBinding.instance.resamplingEnabled;
    return changed ? null : event.localPosition;
  }
}
