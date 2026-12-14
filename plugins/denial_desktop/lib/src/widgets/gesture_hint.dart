import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;

/// A pill that shows where a gesture starts on a phone: the home pill, or
/// the one where the keyboard's swipe starts. It is only paint. With gesture
/// hints off (`appearance.gestureHint`) it is not drawn, while touch, a drag
/// included, still lands where it did, since the gesture's area is the
/// parent's and never this child's.
class GestureHint extends ConsumerWidget {
  const GestureHint({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.appearance.gestureHint,
      ),
    );
    return shown ? child : const SizedBox.shrink();
  }
}
