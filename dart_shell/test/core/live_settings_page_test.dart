import 'dart:convert';

import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/shell.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Settings draws a plugin's page from what the shell publishes. A live page's
// rows reach it again when the state they show changes.

class _Address extends Notifier<String> {
  @override
  String build() => '100.64.0.1';

  void move(String address) => state = address;
}

final _address = NotifierProvider<_Address, String>(_Address.new);

class _StaticPage implements ShellSettingsPage {
  const _StaticPage();

  @override
  String get id => 'test.static';

  @override
  String title(BuildContext context) => 'Static';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(SwitchOption('test.static.on'), label: 'On'),
  ];
}

class _LivePage implements ShellSettingsPage, ShellLiveSettingsPage {
  const _LivePage();

  @override
  String get id => 'test.live';

  @override
  String title(BuildContext context) => 'Live';

  @override
  List<SettingsRow> rows(BuildContext context) => const [];

  @override
  List<SettingsRow> watchRows(BuildContext context, WidgetRef ref) => [
    SettingsRow(
      ChoiceOption('test.live.address', initial: ref.watch(_address)),
      label: 'Address',
    ),
  ];
}

class _RecordingBridge extends DenialBridge {
  final published = <String>[];

  @override
  void publishSettingsPages(String pagesJson) => published.add(pagesJson);
}

/// The value of each page's rows in the last publication, by page id.
Map<String, List<Object?>> _initials(String json) => {
  for (final page in jsonDecode(json) as List<Object?>)
    (page as Map<String, Object?>)['id'] as String: [
      for (final row in page['rows'] as List<Object?>)
        (row as Map<String, Object?>)['initial'],
    ],
};

void main() {
  testWidgets('a live page is published again when its rows change', (
    tester,
  ) async {
    final bridge = _RecordingBridge();
    final container = ProviderContainer(
      overrides: [denialBridgeProvider.overrideWithValue(bridge)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ShellSettingsPagesBinding(
          pages: [_StaticPage(), _LivePage()],
          child: SizedBox.shrink(),
        ),
      ),
    );
    expect(bridge.published, hasLength(1));
    expect(_initials(bridge.published.last), {
      'test.static': [false],
      'test.live': ['100.64.0.1'],
    });

    container.read(_address.notifier).move('100.64.0.2');
    await tester.pump();
    expect(bridge.published, hasLength(2));
    expect(_initials(bridge.published.last)['test.live'], ['100.64.0.2']);

    // The same rows again publish nothing.
    container.read(_address.notifier).move('100.64.0.2');
    await tester.pump();
    expect(bridge.published, hasLength(2));
  });
}
