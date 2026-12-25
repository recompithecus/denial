import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'quota_controller.dart';
import 'quota_press.dart';
import 'quota_rows.dart';
import 'quota_words.dart';

const quotaPageId = 'denial_quota.settings';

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
  String get id => quotaPageId;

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
    return [
      ...quotaRows(
        ref.watch(quotaProvider),
        QuotaWords(clock24: isTwentyFourHourClock(context)),
      ),
      _addressRow,
    ];
  }

  @override
  Future<SettingsPressAnswer> act(WidgetRef ref, SettingsPress press) =>
      pressQuota(ref.read(quotaProvider.notifier), press);
}
