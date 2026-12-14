import 'package:denial_desktop/src/features/setup/first_user_account.dart';
import 'package:denial_desktop/src/state/immersive_gesture_bar.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_desktop/src/widgets/bottom_gesture_handle.dart';
import 'package:denial_desktop/src/widgets/liquid_pill.dart';
import 'package:denial_desktop/src/widgets/shade/shade_progress.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The home pill over a full-screen app, on a 400 x 900 phone.
  Future<ImmersiveGestureBar Function()> pumpHandle(
    WidgetTester tester,
    _Shell shell, {
    bool reducedMotion = false,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          referenceShellProvider.overrideWith(() => shell),
          hapticsServiceProvider.overrideWithValue(
            HapticsService(DenialBridge()),
          ),
          firstUserHelperProvider.overrideWithValue(null),
          shadeSheetProvider.overrideWithValue(false),
        ],
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(disableAnimations: reducedMotion),
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(children: [BottomGestureHandle()]),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(BottomGestureHandle)),
    );
    return () => container.read(immersiveGestureBarProvider);
  }

  testWidgets('over a full-screen app the first swipe only reveals the pill', (
    tester,
  ) async {
    final shell = _Shell();
    final bar = await pumpHandle(tester, shell);
    expect(bar(), ImmersiveGestureBar.hidden);
    expect(find.byType(LiquidPill), findsNothing);

    // A swipe where the pill's area was, above the edge, is the app's.
    await tester.flingFrom(const Offset(200, 860), const Offset(0, -300), 3000);
    await tester.pumpAndSettle();
    expect(bar(), ImmersiveGestureBar.hidden);

    // A home flick from the bottom edge only brings the pill back.
    await tester.flingFrom(const Offset(200, 896), const Offset(0, -300), 3000);
    await tester.pumpAndSettle();
    expect(bar(), ImmersiveGestureBar.revealed);
    expect(find.byType(LiquidPill), findsOneWidget);
    expect(shell.actions, isEmpty);

    // The same flick on the revealed pill goes home.
    await tester.flingFrom(const Offset(200, 888), const Offset(0, -300), 3000);
    await tester.pumpAndSettle();
    expect(shell.actions, contains('goHome'));
    await tester.pump(ImmersiveGestureBarController.timeout);
  });

  testWidgets('with reduced motion the pill comes and goes at once', (
    tester,
  ) async {
    final bar = await pumpHandle(tester, _Shell(), reducedMotion: true);
    await tester.dragFrom(const Offset(200, 896), const Offset(0, -80));
    await tester.pump();
    expect(bar(), ImmersiveGestureBar.revealed);
    expect(find.byType(LiquidPill), findsOneWidget);

    await tester.pump(ImmersiveGestureBarController.timeout);
    expect(bar(), ImmersiveGestureBar.hidden);
    await tester.pump();
    expect(find.byType(LiquidPill), findsNothing);
  });
}

/// A full-screen app in front; the gestures that reach the controller are
/// recorded instead of moving apps.
class _Shell extends ReferenceShellController {
  final actions = <String>[];

  @override
  ReferenceShellState build() => ReferenceShellState.initial(
    ShellState(
      windows: [_window()],
      windowSnapshotSequence: 1,
      locked: false,
      foregroundObjectId: 3,
    ),
  );

  @override
  void dismissEdgePanel() {}

  @override
  void resetGestureDrag({double releaseVelocity = 0}) {}

  @override
  void updateGestureDrag(Offset delta) => actions.add('drag');

  @override
  void goHome({double releaseVelocity = 0}) => actions.add('goHome');

  @override
  void openOverview({double releaseVelocity = 0}) =>
      actions.add('openOverview');
}

DenialWindow _window() => const DenialWindow(
  objectId: 3,
  objectKind: 'xdg',
  surfaceId: 3,
  windowId: 3,
  textureId: 3,
  title: 'video',
  appId: 'video',
  width: 400,
  height: 900,
  surfaceX: 0,
  surfaceY: 0,
  surfaceWidth: 400,
  surfaceHeight: 900,
  textureSourceX: 0,
  textureSourceY: 0,
  textureSourceWidth: 400,
  textureSourceHeight: 900,
  geometryX: 0,
  geometryY: 0,
  geometryWidth: 400,
  geometryHeight: 900,
  monitorId: 1,
  transform: 0,
  scale120: 120,
  contentX: 0,
  contentY: 0,
  contentWidth: 400,
  contentHeight: 900,
  contentKind: DenialWindowContentKind.surfaceTree,
  fullscreen: true,
);
