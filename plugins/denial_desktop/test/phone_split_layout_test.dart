import 'package:denial_desktop/src/state/reference_input_layout_coordinator.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/src/platform/denial_wire.dart';
import 'package:denial_desktop/src/state/phone_split.dart';
import 'package:denial_desktop/src/state/phone_split_layout.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:test/test.dart';

DenialWindow app(int id) => DenialWindow(
  objectId: id,
  objectKind: 'window',
  surfaceId: id,
  windowId: id,
  textureId: id,
  title: 'App $id',
  appId: 'dev.test.$id',
  width: 405,
  height: 896,
  surfaceX: 0,
  surfaceY: 0,
  surfaceWidth: 405,
  surfaceHeight: 896,
  textureSourceX: 0,
  textureSourceY: 0,
  textureSourceWidth: 405,
  textureSourceHeight: 896,
  geometryX: 29,
  geometryY: 72,
  geometryWidth: 360,
  geometryHeight: 620,
  monitorId: 1,
  transform: 0,
  scale120: 120,
  fullscreen: id == 1,
);

class _Routing implements DenialBridge {
  late InputLayoutSnapshot layout;

  @override
  bool publishInputLayout(InputLayoutSnapshot snapshot) {
    layout = snapshot;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final native = ShellState(
    windows: [app(1), app(2), app(3)],
    windowSnapshotSequence: 1,
    locked: false,
    foregroundObjectId: 1,
  );
  final ordinary = ReferenceShellState.initial(native);
  const pair = PhoneSplit(2, 1, share: 3115);
  final phone = ordinary.copyWith(phoneSplit: pair);
  test('desktop layout, focus and fullscreen are independent of a saved phone pair', () {
    final desktop = phone.copyWith(phoneLayout: false);
    expect(desktop.activeSplit, isNull);
    expect(desktop.desk.windows, same(ordinary.desk.windows));
    expect(desktop.deskForegroundObjectId, ordinary.deskForegroundObjectId);
    expect(desktop.deckApps, ordinary.deckApps);
    expect(desktop.statusBarHidden, isTrue);
    final back = desktop.copyWith(phoneLayout: true);
    expect(back.activeSplit?.pair, same(pair));
    expect(back.activeSplit?.pair.share, 3115);
    expect(back.statusBarHidden, isFalse);
  });
  test(
    'a pair travels as one card, survives home and does not take lock input',
    () {
      expect(phone.deckApps.map((app) => app.objectId), [2, 3]);
      expect(phone.deckAppOf(1), 2);
      expect(phone.deckAppOf(2), 2);
      final home = phone.copyWith(clearForegroundObjectId: true);
      expect(home.activeSplit, isNull);
      expect(home.availableSplit?.pair, same(pair));
      expect(phone.copyWith(lockLayerVisible: true).inputWindow, isNull);
      expect(
        phone
            .copyWith(platform: native.copyWith(windows: [app(1), app(3)]))
            .availableSplit,
        isNull,
      );
    },
  );
  test('input and paint leave the edge gestures and pill clear', () {
    final portrait = PhoneSplitLayout(const Size(1216 / 3, 896), pair);
    expect(portrait.first, const Rect.fromLTWH(0, 0, 1216 / 3, 276));
    expect(portrait.second, const Rect.fromLTWH(0, 286, 1216 / 3, 610));
    expect(portrait.hit, const Rect.fromLTRB(32, 257, 1216 / 3 - 32, 305));
    final wide = PhoneSplitLayout(const Size(896, 405), pair);
    expect(wide.first.width, 300);
    expect(wide.hit, const Rect.fromLTRB(281, 48, 329, 353));
    final keys = PhoneSplitLayout(
      const Size(1216 / 3, 896),
      pair,
      keyboard: 397,
      lowerFocused: true,
    );
    expect(keys.first.top, -193);
    expect(keys.second.top, 93);
  });
  test('both locked roots reach the wire, separated by a shell strip', () {
    final bridge = _Routing();
    final input = ReferenceInputLayoutCoordinator(bridge);
    const size = Size(1216 / 3, 896);
    void send(ReferenceShellState state) => input.publish(
      state: state,
      viewSize: size,
      interactions: const ShellInteractionSnapshot.empty(),
    );
    send(phone);
    final snapshot = bridge.layout;
    expect(snapshot.mobilePresentation, isTrue);
    expect(snapshot.windows, hasLength(2));
    expect(snapshot.shellRegions, contains(PhoneSplitLayout(size, pair).hit));
    for (final (index, root) in snapshot.windows.indexed) {
      expect(root.hitTest && root.geometryLocked, isTrue);
      expect(root.targetSurfaceId, index + 1);
      expect(root.phoneSplit, (
        first: index == 0,
        share: 3115,
        lowerFocused: false,
      ));
    }
    expect(snapshot.windows.first.rect.bottom, closeTo(276, .01));
    expect(snapshot.windows.last.rect.top, closeTo(286, .01));
    expect(DenialWireCodec().encodeInputLayout(snapshot), isNotNull);
    send(phone.copyWith(foregroundObjectId: 2));
    expect(bridge.layout.windows.first.phoneSplit?.lowerFocused, isTrue);
    send(phone.copyWith(lockLayerVisible: true));
    expect(bridge.layout.exclusiveShellMode, isTrue);
    expect(bridge.layout.windows.any((root) => root.hitTest), isFalse);
    send(ordinary);
    expect(bridge.layout.windows.single.phoneSplit, isNull);
  });
}
