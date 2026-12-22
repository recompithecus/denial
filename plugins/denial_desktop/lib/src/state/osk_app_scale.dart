import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App size (`apps.scale`), which the keyboard follows as Android's
/// keyboard follows Display size: the sheet is drawn this many times
/// larger, and so is its height ([ReferenceShellMetrics.edgePanelHeight]).
/// 1 leaves it as it is.
final oskAppScaleProvider = Provider<double>(
  (ref) =>
      ref.watch(shellSettingsProvider.select((settings) => settings.appsScale)),
);
