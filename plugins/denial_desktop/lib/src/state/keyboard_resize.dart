import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/models.dart' show DenialWindow;

import 'reference_shell_metrics.dart';

/// The keyboard's height when [window] may be resized above it, zero
/// otherwise.
///
/// With `osk.resizeApps` ([resizeApps]), deniald makes the phone app the
/// keyboard types into shorter by the keyboard's height and marks every app
/// it would resize as laid out around the keyboard
/// ([DenialWindow.keyboardInset]), so the shell does not lift it. The shell
/// then draws such a window at its own height, up to this much above the
/// stage's bottom ([ReferenceShellMetrics.keyboardRoom]), and maps touches
/// the same way.
double keyboardResizeHeight({
  required bool resizeApps,
  required DenialWindow? window,
  required Size viewSize,
  required bool shortcuts,
}) {
  if (!resizeApps || window == null || !window.keyboardInset) return 0.0;
  return ReferenceShellMetrics.edgePanelHeight(viewSize, shortcuts: shortcuts);
}
