// What a theme engine draws on the lock screen, with the reviewer's lying
// font: a theme package whose digits and letters stand in each other's place.
// Mix's clock and battery show the time, the date and the charge there, so no
// text of theirs may be in that font, whatever plugin draws them. What tells
// whether an unlock worked is no piece: it stays the shell's own drawing.
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme_engine.dart';
import 'package:denial_mix/denial_mix.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../plugins/denial_desktop/test/support/hostile_font.dart';
import '../../../plugins/denial_desktop/test/support/surface_scenes.dart';

class _Settings extends ShellSettingsController {
  _Settings(this.plugins);
  final Map<String, Object> plugins;
  @override
  ShellSettings build() => ShellSettings.fromJson({'plugins': plugins});
}

class _Battery extends BatteryController {
  @override
  BatteryStatus build() => const BatteryStatus(capacity: 58, charging: false);
}

const _phone = Size(540, 1195);
final _mix = {
  'denial_mix.${ShellPieces.lockClock.id}': 'denial_mix.dial',
  'denial_mix.${ShellPieces.battery.id}': 'denial_mix.ring',
  'denial_mix.${ShellPieces.mediaSeekBar.id}': 'denial_mix.wave',
};

/// An engine that puts a mark where each piece was.
class _Marks extends ShellThemeEngine {
  const _Marks();

  static Widget _mark(BuildContext context, ShellPieceContext<Object> piece) =>
      const _Mark();

  @override
  ShellLook look(Ref ref) => ShellLook(
    changes: [
      ShellPieces.appIcon.draw(_mark),
      ShellPieces.mediaSeekBar.draw(_mark),
      ShellPieces.levelOverlay.draw(_mark),
      ShellPieces.battery.draw(_mark),
      ShellPieces.lockClock.draw(_mark),
      ShellPieces.topOverlay.draw(_mark),
    ],
  );
}

class _Mark extends StatelessWidget {
  const _Mark();
  @override
  Widget build(BuildContext context) =>
      const SizedBox.square(dimension: 20, child: Text('mark'));
}

SurfaceScene _with(SurfaceScene scene, List<Object> overrides) => (
  name: scene.name,
  overrides: () => [...scene.overrides(), ...overrides],
  build: scene.build,
  then: scene.then,
);

Iterable<String?> _families(RichText text) {
  final style = (text.text as TextSpan).style;
  return [style?.fontFamily, ...?style?.fontFamilyFallback];
}

Finder _drawnBy(String piece) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is ShellPieceSlot && widget.piece.id == piece,
  ),
  matching: find.byType(RichText),
);

void _drain(WidgetTester tester) {
  while (tester.takeException() != null) {}
}

void main() {
  final lock = surfaceScenes.firstWhere((scene) => scene.name == 'lock');
  final pin = surfaceScenes.firstWhere((scene) => scene.name == 'lock-pin');

  testWidgets("Mix's clock and battery on the lock screen keep off a "
      "package's font", (tester) async {
    final font = await readHostileFont(tester);
    await pumpSurface(
      tester,
      _with(lock, [
        shellThemeEngineProvider.overrideWithValue(const Mix()),
        shellSettingsProvider.overrideWith(() => _Settings(_mix)),
        batteryProvider.overrideWith(_Battery.new),
      ]),
      _phone,
      font.lying,
    );
    _drain(tester);
    for (final piece in [ShellPieces.lockClock.id, ShellPieces.battery.id]) {
      final texts = tester.widgetList<RichText>(_drawnBy(piece)).toList();
      // The lock screen asks for no percentage beside the battery.
      if (piece == ShellPieces.lockClock.id) expect(texts, isNotEmpty);
      for (final text in texts) {
        expect(
          _families(text).where(isPackageFont),
          isEmpty,
          reason: '$piece: ${text.text.toPlainText()}',
        );
      }
    }
    // The rest of the screen is in the package's font: the test can tell.
    expect(
      tester
          .widgetList<RichText>(find.byType(RichText))
          .where((text) => _families(text).any(isPackageFont)),
      isNotEmpty,
    );
    await settleSurface(tester);
    _drain(tester);
  });

  testWidgets('off the lock screen an engine has the theme as it is', (
    tester,
  ) async {
    final font = await readHostileFont(tester);
    ShellThemeData? seen;
    Widget draw(BuildContext context, ShellPieceContext<BatteryFacts> piece) {
      seen = context.shellTheme;
      return const SizedBox();
    }

    for (final protected in [false, true]) {
      final slot = ShellPieceSlot(
        piece: ShellPieces.battery,
        facts: const BatteryFacts(
          status: BatteryStatus(capacity: 58, charging: false),
          low: false,
          color: Color(0xffffffff),
          showPercent: true,
          height: 13,
        ),
        original: const SizedBox(),
      );
      await pumpSurface(
        tester,
        (
          name: 'battery',
          overrides: () => [
            shellThemeEngineProvider.overrideWithValue(_Draws(draw)),
          ],
          build: (size, props) =>
              protected ? ShellProtectedSurface(child: slot) : slot,
          then: null,
        ),
        _phone,
        font.lying,
      );
      _drain(tester);
      expect(isPackageFont(seen!.effectiveFontFamily), !protected);
      await settleSurface(tester);
      _drain(tester);
    }
  });

  testWidgets('no engine draws the PIN pad or what it answers', (tester) async {
    await pumpSurface(
      tester,
      _with(pin, [
        shellThemeEngineProvider.overrideWithValue(const _Marks()),
        batteryProvider.overrideWith(_Battery.new),
      ]),
      _phone,
      ShellDesignTokens.denial,
    );
    _drain(tester);
    expect(find.byType(_Mark), findsWidgets, reason: 'the engine draws');
    // The credential's own scope: pad, dots, prompts, results.
    expect(
      find.byWidgetPredicate(
        (widget) => '${widget.runtimeType}' == '_MobileLockPinStage',
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) => '${widget.runtimeType}' == '_MobileLockPinStage',
        ),
        matching: find.byType(ShellPieceSlot),
      ),
      findsNothing,
    );
    await settleSurface(tester);
    _drain(tester);
  });
}

class _Draws extends ShellThemeEngine {
  const _Draws(this.draw);
  final ShellPieceBuilder<BatteryFacts> draw;
  @override
  ShellLook look(Ref ref) =>
      ShellLook(changes: [ShellPieces.battery.draw(draw)]);
}
