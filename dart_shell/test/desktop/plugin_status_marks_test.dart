import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_desktop/src/widgets/shade/plugin_status_marks.dart';
import 'package:denial_desktop/src/widgets/shade/status_glyphs.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shows its mark while [shownProvider] is true.
final shownProvider = NotifierProvider<_Shown, bool>(_Shown.new);

final class _Shown extends Notifier<bool> {
  @override
  bool build() => true;

  void hide() => state = false;
}

final class _ModeIndicator implements ShellStatusIndicator {
  const _ModeIndicator();

  static const icon = IconData(0xe000);

  @override
  String get id => 'test.mode';

  @override
  StatusIndicatorState? watch(BuildContext context, WidgetRef ref) =>
      ref.watch(shownProvider)
      ? const StatusIndicatorState(icon: icon, label: 'Test mode on')
      : null;
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('a plugin mark follows its state at scale $scale', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final container = ProviderContainer(
        overrides: [
          statusIndicatorsProvider.overrideWithValue(const [_ModeIndicator()]),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: PluginStatusMarks(
                color: const Color(0xffffffff),
                scale: scale,
              ),
            ),
          ),
        ),
      );

      final metrics = StatusRowMetrics(scale);
      expect(find.byIcon(_ModeIndicator.icon), findsOneWidget);
      expect(find.bySemanticsLabel('Test mode on'), findsOneWidget);
      // The mark takes the built-in marks' height, then the group gap.
      expect(
        tester.getSize(find.byType(PluginStatusMarks)),
        Size(metrics.iconHeight + metrics.groupGap, metrics.iconHeight),
      );

      container.read(shownProvider.notifier).hide();
      await tester.pump();
      expect(find.byIcon(_ModeIndicator.icon), findsNothing);
      expect(tester.getSize(find.byType(PluginStatusMarks)), Size.zero);
      semantics.dispose();
    });
  }
}
