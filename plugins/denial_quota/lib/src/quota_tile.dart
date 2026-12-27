import 'package:denial_flutter_sdk/dashboard.dart';

import 'quota_controller.dart';
import 'quota_glyphs.dart';
import 'quota_level.dart';
import 'quota_refill.dart';
import 'quota_words.dart';

/// A colour on this tile always means a refill, so a pin alone gives it none.
const _plain = QuickTileTint.plain;

/// The tile for what is known. A screen reader hears in the subtitle what the
/// bar, the colour and the light say.
QuickTileState quotaTileState(QuotaState state, QuotaWords words) {
  final reading = state.reading;
  final left = reading == null ? null : lowestWeek(reading);
  final icon = quotaLevelGlyph(left ?? 0);
  if (state.link == QuotaLink.starting) {
    return QuickTileState(icon: icon, title: 'Quota', tint: _plain);
  }
  if (state.link == QuotaLink.noAddress) {
    return QuickTileState(
      icon: icon,
      title: 'Quota',
      subtitle: 'Set the router address',
      tint: _plain,
    );
  }
  final pinned = reading != null && anyPin(reading, state.now);
  if (!state.live || reading == null) {
    return QuickTileState(
      icon: icon,
      title: 'Quota offline',
      active: pinned,
      tint: _plain,
    );
  }
  final refills = allRefills(reading, state.now);
  final first = refills.firstOrNull;
  return QuickTileState(
    icon: icon,
    title: 'Quota',
    subtitle: [
      if (left != null) '${left.round()}% left',
      if (first != null)
        '${refills.length == 1 ? '1 refill' : '${refills.length} refills'} '
            'by ${words.day(first, state.now)}',
      if (pinned) 'pinned',
    ].join(', '),
    active: pinned,
    tint: switch (first) {
      null => _plain,
      final at when expiresSoon(at, state.now) => QuickTileTint.warning,
      _ => QuickTileTint.accent,
    },
  );
}
