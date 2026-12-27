@Plugin()
/// AI quota: a tile, and a page in Settings.
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings_pages.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/quota_controller.dart';
import 'src/quota_press.dart';
import 'src/quota_rows.dart';
import 'src/quota_tile.dart';
import 'src/quota_words.dart';

// The plugin manager finds only the contributions this file declares, not
// those it exports.

const _pageId = 'denial_quota.settings';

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
  void activate(WidgetRef ref) => openPluginSettingsPage(ref, _pageId);
}

/// Settings › Plugins › Quota: every account's windows, its pin and its
/// refills.
@Provides(ShellSettingsPage)
final class QuotaSettingsPage
    implements
        ShellSettingsPage,
        ShellLiveSettingsPage,
        ShellSettingsPageActions {
  const QuotaSettingsPage();

  @override
  String get id => _pageId;

  @override
  String title(BuildContext context) => 'Quota';

  static const _addressRow = SettingsRow(
    routerAddressOption,
    label: 'Router URL',
  );

  @override
  List<SettingsEntry> rows(BuildContext context) => const [_addressRow];

  @override
  List<SettingsEntry> watchRows(BuildContext context, WidgetRef ref) {
    // Settings alone keeps the page read: this runs when nobody looks, too.
    if (ref.watch(settingsPagesShownProvider)) ref.watch(quotaPollProvider);
    final state = ref.watch(quotaProvider);
    return [
      ...quotaRows(state, QuotaWords(clock24: isTwentyFourHourClock(context))),
      if (state.unreached) _addressRow,
    ];
  }

  @override
  Future<SettingsPressAnswer> act(WidgetRef ref, SettingsPress press) =>
      pressQuota(ref.read(quotaProvider.notifier), press);
}
