import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../live_settings_page.dart';
import '../../plugin_settings.dart';
import '../platform/denial_bridge.dart';
import '../platform/denial_bridge_provider.dart';

/// Tells Settings which pages the composition's plugins have. Mounted under
/// the shell's localizations, so a change of language publishes them again.
/// A [ShellLiveSettingsPage]'s rows are watched: a change publishes again.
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
  String _published = '[]';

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

  static Map<String, Object> _describe(SettingsEntry entry) => switch (entry) {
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

  @override
  Widget build(BuildContext context) {
    _publish();
    return widget.child;
  }
}
