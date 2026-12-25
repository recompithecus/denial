import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings_pages.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'quota_controller.dart';
import 'quota_glyphs.dart';
import 'quota_level.dart';
import 'quota_page.dart';
import 'quota_refill.dart';
import 'quota_words.dart';

/// "AI" over what is left. A tap opens the page; nothing is switched here.
@Provides(ShellQuickTile)
final class QuotaTile implements ShellQuickTile {
  const QuotaTile();

  @override
  String get id => 'denial_quota.tile';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    // Quick settings watches its tiles only while it shows.
    ref.watch(quotaPollProvider);
    return quotaTileState(
      ref.watch(quotaProvider),
      QuotaWords(clock24: isTwentyFourHourClock(context)),
    );
  }

  @override
  void activate(WidgetRef ref) => openPluginSettingsPage(ref, quotaPageId);
}

/// The tile for what is known. A screen reader hears in the subtitle what the
/// bar, the colour and the light say.
QuickTileState quotaTileState(QuotaState state, QuotaWords words) {
  final reading = state.reading;
  final left = reading == null ? null : lowestWeek(reading);
  final icon = quotaLevelGlyph(left ?? 0);
  if (state.link == QuotaLink.starting) {
    return QuickTileState(icon: icon, title: 'Quota');
  }
  final pinned = reading != null && anyPin(reading, state.now);
  if (!state.live || reading == null) {
    return QuickTileState(icon: icon, title: 'Quota offline', active: pinned);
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
      null => QuickTileTint.none,
      final at when expiresSoon(at, state.now) => QuickTileTint.warning,
      _ => QuickTileTint.refill,
    },
  );
}
