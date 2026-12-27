import 'dart:math';

import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart';
import 'package:denial_flutter_sdk/platform.dart'
    show AuthenticationPromptStyle;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_sdk/system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'surface_scenes.dart';

/// A phone at its smallest, and the RedMagic (1216 x 2688 at scale 2), each
/// upright and turned.
const pinSizes = <String, Size>{
  'small upright': Size(360, 640),
  'small turned': Size(640, 360),
  'asama upright': Size(608, 1344),
  'asama turned': Size(1344, 608),
};

/// The least a key may measure across: what a finger hits.
const leastKey = 48.0;

class _Locked extends AuthenticationController {
  _Locked({
    this.rejected = false,
    this.password = false,
    this.over = false,
    this.wrong,
  });
  final bool rejected;
  final bool password;

  /// The password was refused, and nothing asks for the next one yet.
  final bool over;
  final String? wrong;
  @override
  AuthenticationState build() {
    super.build();
    return AuthenticationState(
      synchronized: true,
      locked: true,
      available: true,
      busy: password && !over,
      attemptId: 0,
      cooldown: Duration.zero,
      statusMessage: null,
      prompt: password && !over
          ? const AuthenticationPrompt(
              attemptId: 0,
              sequence: 1,
              style: AuthenticationPromptStyle.echoOff,
              message: 'Password',
            )
          : null,
      resultMessage: wrong,
      resultIsError: wrong != null,
      fingerprintRejected: rejected,
      fingerprintAfterTyped: true,
      pinLength: password ? 0 : 12,
    );
  }

  @override
  void begin({bool password = false}) {}
}

class _Battery extends BatteryController {
  @override
  BatteryStatus build() => const BatteryStatus(capacity: 80, charging: false);
}

/// The phone's lock with [notes], opened by a swipe up from its pill, as a
/// thumb does; with [sim], the SIM's pad, which opens by itself, and with
/// [password], the password's panel in place of a pad, saying [wrong]. [inset] is
/// what the screen keeps for its camera and corners. [deniald] answers in place
/// of a lock that stays as it is.
SurfaceScene pinScene({
  bool sim = false,
  bool rejected = false,
  bool password = false,
  bool over = false,
  String? wrong,
  Color wallpaper = const Color(0xff000000),
  int notes = 0,
  EdgeInsets inset = EdgeInsets.zero,
  AuthenticationController Function()? deniald,
}) => (
  name: 'pin',
  overrides: () => [
    // Its notifications; the lock's state is this scene's own.
    ...lockOfScene('pin', surfaceApps(notes)).overrides().skip(1),
    authenticationProvider.overrideWith(
      deniald ??
          () => _Locked(
            rejected: rejected,
            password: password,
            over: over,
            wrong: wrong,
          ),
    ),
    referenceShellProfileProvider.overrideWithValue(
      ReferenceShellProfile.mobile,
    ),
    // No system bus: a test pumps hundreds of these, one connection each.
    batteryProvider.overrideWith(_Battery.new),
    mediaPlaybackProvider.overrideWith((ref) => const Stream.empty()),
    mobileNetworkProvider.overrideWith(
      (ref) => Stream.value(
        sim
            ? const MobileNetworkSnapshot(
                modemPath: '/modem',
                simPath: '/sim',
                simPresence: MobileSimPresence.present,
                unlockRequired: 2,
                pinRetries: 3,
              )
            : const MobileNetworkSnapshot(),
      ),
    ),
  ],
  build: (size, props) => Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(padding: inset, viewPadding: inset),
      child: ColoredBox(
        color: wallpaper,
        child: const LockScreenLayer(unlockProgress: kAlwaysDismissedAnimation),
      ),
    ),
  ),
  then: (tester, size, props) async {
    if (!sim) {
      await tester.flingFrom(
        Offset(size.width / 2, size.height - 24),
        Offset(0, -size.height * 0.6),
        2000,
      );
    }
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  },
);

Finder _named(String type) =>
    find.byWidgetPredicate((widget) => widget.runtimeType.toString() == type);

/// The digits' keys, from 0 to 9.
List<Element> digitKeys() => _named('_PinDigitKey').evaluate().toList()
  ..sort(
    (a, b) => ((a.widget as dynamic).digit as int).compareTo(
      (b.widget as dynamic).digit as int,
    ),
  );

/// Delete and confirm.
List<Element> iconKeys() => _named('_PinIconKey').evaluate().toList();

/// How tall the row of PIN dots is drawn.
double dotsHeight() => rectOf(_named('_PinDots').evaluate().single).height;

Rect rectOf(Element element) {
  final box = element.renderObject! as RenderBox;
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

/// The contrast between the lightest and the darkest point drawn in [rect].
Future<double> drawnContrast(WidgetTester tester, Rect rect) async {
  final board = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(surfaceBoard),
  );
  return (await tester.runAsync(() async {
    final image = await board.toImage();
    final bytes = (await image.toByteData())!;
    var least = 1.0, most = 0.0;
    for (var y = rect.top.ceil(); y < rect.bottom; y++) {
      for (var x = rect.left.ceil(); x < rect.right; x++) {
        final at = (y * image.width + x) * 4;
        final light = Color.fromARGB(
          255,
          bytes.getUint8(at),
          bytes.getUint8(at + 1),
          bytes.getUint8(at + 2),
        ).computeLuminance();
        least = min(least, light);
        most = max(most, light);
      }
    }
    image.dispose();
    return (most + 0.05) / (least + 0.05);
  }))!;
}

/// The part of a digit's key its digit is drawn in, clear of the key's edge.
Rect digitFace(Element key) {
  final rect = rectOf(key);
  return Rect.fromLTRB(
    rect.left + 24,
    rect.top + 12,
    rect.right - 24,
    rect.bottom - 12,
  );
}

/// What keeps the pad on screen from being used, or empty: [icons] glyph
/// keys and ten digits, each whole on the screen, large enough, its own at
/// every point a finger hits, its label inside it and large enough to read,
/// and nothing of the stage or the hint over it.
List<String> padFaults(
  WidgetTester tester,
  Size size, {
  int icons = 0,
  EdgeInsets inset = EdgeInsets.zero,
}) {
  final screen = inset.deflateRect(Offset.zero & size).inflate(0.01);
  final faults = <String>[];
  final digits = digitKeys();
  final glyphs = iconKeys();
  if (digits.length != 10) faults.add('${digits.length} digits');
  if (glyphs.length != icons) faults.add('${glyphs.length} glyph keys');
  final keys = [...digits, ...glyphs];
  final rects = [for (final key in keys) rectOf(key)];
  for (final (index, key) in keys.indexed) {
    final rect = rects[index];
    final name = index < digits.length ? 'key $index' : 'glyph key';
    if (!screen.contains(rect.topLeft) || !screen.contains(rect.bottomRight)) {
      faults.add('$name off screen at $rect');
      continue;
    }
    if (rect.shortestSide < leastKey - 0.01) {
      faults.add('$name only ${rect.shortestSide}');
    }
    for (final (dx, dy) in const [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]) {
      final at = rect.center + Offset(dx * rect.width, dy * rect.height) * 0.45;
      final hit = tester.hitTestOnBinding(at).path.any((entry) {
        var node = entry.target is RenderObject
            ? entry.target as RenderObject
            : null;
        while (node != null && node != key.renderObject) {
          node = node.parent;
        }
        return node != null;
      });
      if (!hit) faults.add('$name not hit at $at');
    }
    final label = find
        .descendant(
          of: find.byElementPredicate((element) => element == key),
          matching: find.byType(RichText),
        )
        .evaluate()
        .first;
    final box = rectOf(label);
    if (!rect.inflate(0.5).contains(box.topLeft) ||
        !rect.inflate(0.5).contains(box.bottomRight)) {
      faults.add('$name label outside it: $box in $rect');
    }
    if (box.height < 9) faults.add('$name label only ${box.height} tall');
    for (final (other, there) in rects.indexed) {
      if (other > index && rect.deflate(0.01).overlaps(there)) {
        faults.add('$name overlaps another');
      }
    }
  }
  if (rects.isEmpty) return faults;
  final pad = rects.reduce((a, b) => a.expandToInclude(b)).deflate(0.01);
  for (final element in [
    ..._named('_PinDots').evaluate(),
    ..._named('_PinLink').evaluate(),
    ...find.text('Enter PIN').evaluate(),
    ...find.byKey(const ValueKey('fingerprint-rejected')).evaluate(),
  ]) {
    final rect = rectOf(element);
    if (rect.isFinite && !rect.isEmpty && rect.overlaps(pad)) {
      faults.add('${element.widget.runtimeType} over the pad: $rect on $pad');
    }
  }
  return faults;
}
