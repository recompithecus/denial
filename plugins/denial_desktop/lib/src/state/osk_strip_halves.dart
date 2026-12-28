import 'package:denial_flutter_sdk/settings.dart'
    show ShellOskLandscapeStrip, shellSettingsProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Layout C: the split keyboard's suggestions run along its top edge, over
/// the halves, and the keyboard is [ReferenceShellMetrics.oskHalvesStripHeight]
/// taller (`osk.landscapeStrip: "halves"`).
final oskStripOverHalvesProvider = Provider<bool>(
  (ref) => ref.watch(
    shellSettingsProvider.select(
      (settings) =>
          settings.osk.landscapeStrip == ShellOskLandscapeStrip.halves,
    ),
  ),
);
