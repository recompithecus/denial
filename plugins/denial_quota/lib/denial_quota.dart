@Plugin()
/// AI quota: the tile alone, for a Denial whose Settings has no quota page.
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/quota_controller.dart';
import 'src/quota_tile.dart';
import 'src/quota_words.dart';

/// "AI" over what is left. Nothing is switched here.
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

  /// The page it opens comes with the next Settings. Until then a tap reads
  /// the router again.
  @override
  void activate(WidgetRef ref) => ref.read(quotaProvider.notifier).refresh();
}
