import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../live_settings_page.dart';
import '../../plugin_settings.dart';
import '../platform/bridge/plugin_pages_client.dart';
import '../platform/denial_bridge.dart';
import '../platform/denial_bridge_provider.dart';
import 'settings_row_wire.dart';

/// Tells Settings which pages the composition's plugins have. Mounted under
/// the shell's localizations, so a change of language publishes them again.
/// A [ShellLiveSettingsPage]'s rows are watched: a change publishes again.
/// What Settings presses on a page goes to its [ShellSettingsPageActions].
class ShellSettingsPagesBinding extends ConsumerStatefulWidget {
  const ShellSettingsPagesBinding({
    super.key,
    required this.pages,
    required this.child,
  });

  final List<ShellSettingsPage> pages;
  final Widget child;

  @override
  ConsumerState<ShellSettingsPagesBinding> createState() =>
      _ShellSettingsPagesBindingState();
}

class _ShellSettingsPagesBindingState
    extends ConsumerState<ShellSettingsPagesBinding> {
  late final DenialBridge _bridge = ref.read(denialBridgeProvider);
  late final StreamSubscription<DenialPluginPageEvent> _presses;
  String _published = '[]';

  @override
  void initState() {
    super.initState();
    _presses = _bridge.pluginPageEvents.listen(_onPageEvent);
  }

  @override
  void dispose() {
    unawaited(_presses.cancel());
    super.dispose();
  }

  // Runs after a language change, a new list of pages, and a change in what
  // a live page watches: each rebuilds this widget.
  void _publish() {
    final pages = jsonEncode([
      for (final page in widget.pages)
        {
          'id': page.id,
          'title': page.title(context),
          'rows': [
            for (final row in switch (page) {
              final ShellLiveSettingsPage live => live.watchRows(context, ref),
              _ => page.rows(context),
            })
              _describe(row),
          ],
        },
    ]);
    if (pages == _published) return;
    _published = pages;
    _bridge.publishSettingsPages(pages);
  }

  static Map<String, Object?> _describe(SettingsEntry entry) => switch (entry) {
    SettingsLiveRow() => describeLiveRow(entry),
    SettingsRow() => _describeRow(entry),
    SettingsSubpage(:final on) => {
      'kind': 'page',
      'id': entry.id,
      'label': entry.label,
      'description': entry.description,
      if (on != null) 'on': {'id': on.id, 'initial': on.initial},
      'rows': [for (final row in entry.rows) _describeRow(row)],
    },
  };

  static Map<String, Object> _describeRow(SettingsRow row) => {
    'id': row.option.id,
    'label': row.label,
    'description': row.description,
    'initial': ?row.option.initial,
    ...switch (row.option) {
      SwitchOption() => {'kind': 'switch'},
      SliderOption(:final min, :final max, :final step, :final unit) => {
        'kind': 'slider',
        'min': min,
        'max': max,
        'step': ?step,
        'unit': unit,
      },
      ChoiceOption() => {
        'kind': 'choice',
        'choices': [
          for (final MapEntry(:key, :value) in row.choices.entries)
            {'value': key, 'label': value},
        ],
      },
      TextOption() => {'kind': 'text'},
      ColorOption() => {'kind': 'color', 'none': row.noColor},
    },
  };

  /// Presses still with their page, by the id Settings gave each.
  final Map<String, Future<SettingsPressAnswer>> _running = {};

  void _onPageEvent(DenialPluginPageEvent event) {
    if (event is DenialPluginPagePress && mounted) unawaited(_press(event));
  }

  Future<void> _press(DenialPluginPagePress press) async {
    final answer = await _running.putIfAbsent(
      press.pressId,
      // A block: a callback that returns the future would wait for itself.
      () => _act(press).whenComplete(() {
        _running.remove(press.pressId);
      }),
    );
    // Settings reads the page as soon as it has the answer. What the press
    // changed is published with the next frame, so that goes first.
    if (WidgetsBinding.instance.hasScheduledFrame) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    _bridge.answerPluginPagePress(press.requestId, switch (answer.outcome) {
      SettingsPressOutcome.done => DenialPluginPageOutcome.done,
      SettingsPressOutcome.refused => DenialPluginPageOutcome.refused,
      SettingsPressOutcome.uncertain => DenialPluginPageOutcome.uncertain,
    }, answer.message);
  }

  Future<SettingsPressAnswer> _act(DenialPluginPagePress press) async {
    final page = widget.pages
        .where((page) => page.id == press.page)
        .firstOrNull;
    if (page is! ShellSettingsPageActions) {
      return const SettingsPressAnswer.refused('This page has no buttons.');
    }
    try {
      return await (page as ShellSettingsPageActions).act(
        ref,
        SettingsPress(
          row: press.row,
          action: press.action,
          requestId: press.pressId,
        ),
      );
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'Denial plugin settings',
          context: ErrorDescription(
            'pressing ${press.action} on ${press.page}',
          ),
        ),
      );
      // It may have done something before it failed.
      return const SettingsPressAnswer.uncertain('No clear answer.');
    }
  }

  @override
  Widget build(BuildContext context) {
    _publish();
    return widget.child;
  }
}
