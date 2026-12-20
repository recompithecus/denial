/// Marks in the phone's status bar.
library;

import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

/// A mark at the start of the phone status bar's right group, before the
/// connectivity marks, for a state the user turned on and should not forget
/// (a mode, a hold, a recording). The host draws it at the status marks'
/// height and color, over apps and in the open shade's header alike.
@ExtensionPoint(cardinality: ContributionCardinality.zeroOrMore)
abstract interface class ShellStatusIndicator {
  /// Unique, package-qualified identity.
  String get id;

  /// What the mark shows now, from the providers it watches through [ref].
  /// Null leaves it out; most indicators show only while their state is on.
  StatusIndicatorState? watch(BuildContext context, WidgetRef ref);
}

@immutable
final class StatusIndicatorState {
  const StatusIndicatorState({required this.icon, required this.label});

  /// Drawn in the status foreground at the height of the status marks.
  final IconData icon;

  /// What a screen reader says for the mark.
  final String label;
}
