const recentsStatsOption = 'denial_desktop.recents_stats_action';

/// The setting stores a desktop id, not an executable. Only an exact match
/// in the live launcher catalog may turn the panel into a button.
T? recentsStatsTarget<T>(
  Object? action,
  Iterable<T> apps,
  String? Function(T) desktopId,
) {
  final id = action ?? 'org.denialwm.Tasks';
  if (id is! String || id.isEmpty || id == 'none') return null;
  final file = id.endsWith('.desktop') ? id : '$id.desktop';
  return apps.where((app) => desktopId(app) == file).firstOrNull;
}
