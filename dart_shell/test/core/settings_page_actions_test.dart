import 'dart:async';
import 'dart:convert';

import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/shell.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Settings is another program: the rows it gets and the answers to what it
// presses are a contract, "Plugin settings pages" in control-v1.md.

const _requestId = '0b8c7d0e-6a1f-4c2b-9d3e-1f2a3b4c5d6e';

const _bar = SettingsBar(
  label: '7d',
  remaining: 17,
  value: '17',
  reset: '1d',
  tone: SettingsTone.warning,
  pace: 20.5,
);

const _rows = <SettingsEntry>[
  SettingsRow(TextOption('test.url', initial: 'https://a'), label: 'Address'),
  SettingsHeading('claude', label: 'Claude', trailing: 'Auto', icon: 'M0 0h24'),
  SettingsHeading('codex', label: 'Codex'),
  SettingsMeters(
    'claude/work',
    label: 'work',
    description: 'Back at 1:40 AM',
    bars: [
      _bar,
      SettingsBar(label: 'Fable', remaining: 0, value: '0'),
    ],
  ),
  SettingsButtons(
    'claude/work/pin',
    buttons: [
      SettingsButton('until_drained', label: 'Until drained', selected: true),
      SettingsButton('unpin', label: 'Unpin', enabled: false),
    ],
  ),
  SettingsAction(
    'claude/work/refill',
    label: '1 refill',
    note: 'by Oct 22',
    noteTone: SettingsTone.bad,
    icon: 'M1 1h2',
    button: SettingsButton('refill', label: 'Refill'),
    confirmation: SettingsConfirmation(
      title: 'Refill Claude, work?',
      line: 'Next reset is still Sat 8:00 AM.',
      before: [_bar],
      after: [
        SettingsBar(
          label: '7d',
          remaining: 100,
          value: '100',
          reset: '1d',
          tone: SettingsTone.warning,
          pace: 20.5,
          added: 83,
        ),
      ],
      confirmLabel: 'Refill',
      held: "Claude won't take a refill yet.",
    ),
  ),
  SettingsAction(
    'plain',
    label: 'Again',
    button: SettingsButton('again', label: 'Again', enabled: false),
  ),
  SettingsSwitch('charger', label: 'Charger', description: 'Why', on: true),
  SettingsSwitch('wifi', label: 'Wi-Fi', on: false, enabled: false),
  SettingsChoice(
    'cores',
    label: 'Cores',
    picked: '2',
    choices: {'1': 'One', '2': 'Two'},
  ),
  SettingsNotice(
    'offline',
    text: "Can't reach quota · 3 min ago",
    tone: SettingsTone.warning,
  ),
];

final class _Page
    implements
        ShellSettingsPage,
        ShellLiveSettingsPage,
        ShellSettingsPageActions {
  _Page(this.onAct);

  final Future<SettingsPressAnswer> Function(SettingsPress press) onAct;

  @override
  String get id => 'test.page';

  @override
  String title(BuildContext context) => 'Quota';

  @override
  List<SettingsRow> rows(BuildContext context) => const [];

  @override
  List<SettingsEntry> watchRows(BuildContext context, WidgetRef ref) => _rows;

  @override
  Future<SettingsPressAnswer> act(WidgetRef ref, SettingsPress press) =>
      onAct(press);
}

final class _QuietPage implements ShellSettingsPage {
  const _QuietPage();

  @override
  String get id => 'test.quiet';

  @override
  String title(BuildContext context) => 'Quiet';

  @override
  List<SettingsRow> rows(BuildContext context) => const [];
}

final class _On extends Notifier<bool> {
  @override
  bool build() => false;

  void turn() => state = !state;
}

final _on = NotifierProvider<_On, bool>(_On.new);

/// A page whose one switch a press turns.
final class _SwitchPage
    implements
        ShellSettingsPage,
        ShellLiveSettingsPage,
        ShellSettingsPageActions {
  const _SwitchPage();

  @override
  String get id => 'test.switch';

  @override
  String title(BuildContext context) => 'Switch';

  @override
  List<SettingsEntry> rows(BuildContext context) => const [];

  @override
  List<SettingsEntry> watchRows(BuildContext context, WidgetRef ref) => [
    SettingsSwitch('on', label: 'On', on: ref.watch(_on)),
  ];

  @override
  Future<SettingsPressAnswer> act(WidgetRef ref, SettingsPress press) async {
    ref.read(_on.notifier).turn();
    return const SettingsPressAnswer.done();
  }
}

typedef _Answer = (int, DenialPluginPageOutcome, String);

class _Bridge extends DenialBridge {
  String published = '';
  final events = StreamController<DenialPluginPageEvent>.broadcast(sync: true);
  final answers = <_Answer>[];

  @override
  void publishSettingsPages(String pagesJson) => published = pagesJson;

  @override
  Stream<DenialPluginPageEvent> get pluginPageEvents => events.stream;

  @override
  void answerPluginPagePress(
    int requestId,
    DenialPluginPageOutcome outcome,
    String message,
  ) => answers.add((requestId, outcome, message));

  void press(int id, {String page = 'test.page', String press = _requestId}) =>
      events.add(
        DenialPluginPagePress(
          requestId: id,
          page: page,
          row: 'claude/work/refill',
          action: 'refill',
          pressId: press,
        ),
      );
}

Future<_Bridge> _mount(
  WidgetTester tester,
  Future<SettingsPressAnswer> Function(SettingsPress press) onAct,
) async {
  final bridge = _Bridge();
  addTearDown(bridge.events.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [denialBridgeProvider.overrideWithValue(bridge)],
      child: ShellSettingsPagesBinding(
        pages: [_Page(onAct), const _QuietPage()],
        child: const SizedBox.shrink(),
      ),
    ),
  );
  return bridge;
}

Future<SettingsPressAnswer> _done(SettingsPress press) async =>
    const SettingsPressAnswer.done();

void main() {
  testWidgets('each kind of row reaches Settings as control-v1 says', (
    tester,
  ) async {
    final bridge = await _mount(tester, _done);
    final page = (jsonDecode(bridge.published) as List).first as Map;
    final bar = {
      'label': '7d',
      'remaining': 17,
      'value': '17',
      'reset': '1d',
      'tone': 'warning',
      'pace': 20.5,
    };
    expect(page['id'], 'test.page');
    expect(page['title'], 'Quota');
    expect(page['rows'], [
      {
        'id': 'test.url',
        'label': 'Address',
        'description': '',
        'kind': 'text',
        'initial': 'https://a',
      },
      {
        'id': 'claude',
        'label': 'Claude',
        'description': '',
        'kind': 'heading',
        'initial': null,
        'trailing': 'Auto',
        'icon': 'M0 0h24',
      },
      {
        'id': 'codex',
        'label': 'Codex',
        'description': '',
        'kind': 'heading',
        'initial': null,
        'trailing': '',
      },
      {
        'id': 'claude/work',
        'label': 'work',
        'description': 'Back at 1:40 AM',
        'kind': 'meters',
        'initial': null,
        'bars': [
          bar,
          {
            'label': 'Fable',
            'remaining': 0,
            'value': '0',
            'reset': '',
            'tone': 'none',
          },
        ],
      },
      {
        'id': 'claude/work/pin',
        'label': '',
        'description': '',
        'kind': 'actions',
        'initial': null,
        'buttons': [
          {
            'id': 'until_drained',
            'label': 'Until drained',
            'enabled': true,
            'selected': true,
          },
          {
            'id': 'unpin',
            'label': 'Unpin',
            'enabled': false,
            'selected': false,
          },
        ],
      },
      {
        'id': 'claude/work/refill',
        'label': '1 refill',
        'description': '',
        'kind': 'action',
        'initial': null,
        'button': {'id': 'refill', 'label': 'Refill', 'enabled': true},
        'note': 'by Oct 22',
        'noteTone': 'bad',
        'icon': 'M1 1h2',
        'confirm': {
          'title': 'Refill Claude, work?',
          'line': 'Next reset is still Sat 8:00 AM.',
          'before': [bar],
          'after': [
            {...bar, 'remaining': 100, 'value': '100', 'added': 83},
          ],
          'confirmLabel': 'Refill',
          'held': "Claude won't take a refill yet.",
        },
      },
      {
        'id': 'plain',
        'label': 'Again',
        'description': '',
        'kind': 'action',
        'initial': null,
        'button': {'id': 'again', 'label': 'Again', 'enabled': false},
        'note': '',
        'noteTone': 'none',
      },
      {
        'id': 'charger',
        'label': 'Charger',
        'description': 'Why',
        'kind': 'action',
        'initial': null,
        'button': {'id': 'off', 'label': 'Turn off', 'enabled': true},
        'note': 'On',
        'noteTone': 'none',
        'on': true,
      },
      {
        'id': 'wifi',
        'label': 'Wi-Fi',
        'description': '',
        'kind': 'action',
        'initial': null,
        'button': {'id': 'on', 'label': 'Turn on', 'enabled': false},
        'note': 'Off',
        'noteTone': 'none',
        'on': false,
      },
      {
        'id': 'cores',
        'label': 'Cores',
        'description': '',
        'kind': 'action',
        'initial': null,
        // The next one, for a Settings that draws a button.
        'button': {'id': '1', 'label': 'Change', 'enabled': true},
        'note': 'Two',
        'noteTone': 'none',
        'choices': [
          {'value': '1', 'label': 'One'},
          {'value': '2', 'label': 'Two'},
        ],
        'picked': '2',
      },
      {
        'id': 'offline',
        'label': '',
        'description': '',
        'kind': 'notice',
        'initial': null,
        'text': "Can't reach quota · 3 min ago",
        'tone': 'warning',
      },
    ]);
  });

  testWidgets('a press reaches its page, and the answer goes back', (
    tester,
  ) async {
    final pressed = <SettingsPress>[];
    var next = const SettingsPressAnswer.done();
    final bridge = await _mount(tester, (press) async {
      pressed.add(press);
      return next;
    });
    bridge.press(1);
    await tester.pump();
    next = const SettingsPressAnswer.refused('Not now.');
    bridge.press(2);
    await tester.pump();
    next = const SettingsPressAnswer.uncertain('No clear answer.');
    bridge.press(3);
    await tester.pump();
    expect(bridge.answers, <_Answer>[
      (1, DenialPluginPageOutcome.done, ''),
      (2, DenialPluginPageOutcome.refused, 'Not now.'),
      (3, DenialPluginPageOutcome.uncertain, 'No clear answer.'),
    ]);
    expect(pressed.first.row, 'claude/work/refill');
    expect(pressed.first.action, 'refill');
    expect(pressed.first.requestId, _requestId);
  });

  testWidgets('what a press changed is published before its answer', (
    tester,
  ) async {
    final bridge = _Bridge();
    addTearDown(bridge.events.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [denialBridgeProvider.overrideWithValue(bridge)],
        child: const ShellSettingsPagesBinding(
          pages: [_SwitchPage()],
          child: SizedBox.shrink(),
        ),
      ),
    );
    expect(bridge.published, contains('"on":false'));
    bridge.press(1, page: 'test.switch');
    await tester.idle();
    expect(bridge.answers, isEmpty);
    await tester.pump();
    expect(bridge.published, contains('"on":true'));
    expect(bridge.answers.single.$2, DenialPluginPageOutcome.done);
  });

  testWidgets('a repeat joins the press that still runs', (tester) async {
    final answer = Completer<SettingsPressAnswer>();
    var runs = 0;
    final bridge = await _mount(tester, (_) {
      runs++;
      return answer.future;
    });
    bridge
      ..press(1)
      ..press(2);
    await tester.pump();
    expect(runs, 1);
    expect(bridge.answers, isEmpty);
    bridge.press(3, press: '1b8c7d0e-6a1f-4c2b-9d3e-1f2a3b4c5d6e');
    expect(runs, 2);
    answer.complete(const SettingsPressAnswer.done());
    await tester.pump();
    expect(
      bridge.answers.map((answer) => answer.$1),
      unorderedEquals([1, 2, 3]),
    );
  });

  testWidgets('a page that fails leaves the outcome open', (tester) async {
    final bridge = await _mount(tester, (_) => throw StateError('broken'));
    bridge.press(1);
    await tester.pump();
    expect(tester.takeException(), isStateError);
    expect(bridge.answers.single.$2, DenialPluginPageOutcome.uncertain);
  });

  testWidgets('a page without buttons refuses a press', (tester) async {
    final bridge = await _mount(tester, _done);
    bridge
      ..press(1, page: 'test.quiet')
      ..press(2, page: 'test.gone');
    await tester.pump();
    expect(bridge.answers.map((answer) => answer.$2).toSet(), {
      DenialPluginPageOutcome.refused,
    });
    expect(bridge.answers, hasLength(2));
  });

  testWidgets('a page is shown while Settings reads it', (tester) async {
    final bridge = await _mount(tester, _done);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ShellSettingsPagesBinding)),
    );
    final shown = container.listen(settingsPagesShownProvider, (_, _) {});
    expect(shown.read(), isFalse);
    bridge.events.add(const DenialPluginPagesRead());
    expect(shown.read(), isTrue);
    await tester.pump(const Duration(seconds: 10));
    bridge.events.add(const DenialPluginPagesRead());
    await tester.pump(const Duration(seconds: 11));
    expect(shown.read(), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(shown.read(), isFalse);
  });
}
