// The floating surfaces that only show when something asks for them (a
// volume key, a selection, a turned phone, an app that wants a password), as
// scenes for pumpSurface.
import 'package:denial_desktop/src/features/mobile/mobile_rotate_button.dart';
import 'package:denial_desktop/src/features/mobile/mobile_selection_overlay_layer.dart';
import 'package:denial_desktop/src/launcher/home_grid_geometry.dart';
import 'package:denial_desktop/src/launcher/home_interactions.dart';
import 'package:denial_desktop/src/launcher/widgets/home_resize_frame.dart';
import 'package:denial_desktop/src/launcher/widgets/home_menu.dart';
import 'package:denial_desktop/src/launcher/widgets/home_sheet.dart';
import 'package:denial_desktop/src/launcher/widgets/home_widget_picker.dart';
import 'package:denial_desktop/src/state/system_level_hud.dart';
import 'package:denial_desktop/src/widgets/connectivity/bluetooth_detail_surface.dart';
import 'package:denial_desktop/src/widgets/connectivity/wifi_detail_surface.dart';
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart';
import 'package:denial_desktop/src/widgets/mobile_volume_hud.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'desk_scenes.dart';
import 'surface_scenes.dart';

/// The compositor offering a turn, a selection and a password prompt.
class _Bridge extends DenialBridge {
  _Bridge({this.pinLength = 0, this.fingerprint = false});
  final int pinLength;
  final bool fingerprint;

  @override
  Stream<int> get rotationOffers => Stream.value(1);

  @override
  void syncUserVerification() {}

  @override
  Stream<DenialUserVerificationEvent> get userVerifications => Stream.value(
    DenialUserVerificationShown(
      DenialUserVerification(
        id: 1,
        pinLength: pinLength,
        passwordAllowed: true,
        fingerprint: fingerprint,
        app: 'Vault',
        title: 'Unlock the vault',
        description: 'Your password opens it.',
      ),
    ),
  );

  @override
  DenialTextInputState get currentTextInputState => const DenialTextInputState(
    active: true,
    inputPanelVisible: false,
    legacy: false,
    contentHint: 0,
    contentPurpose: 0,
    selectionSerial: 1,
    selectionEditable: true,
  );

  @override
  Stream<DenialTextInputState> get textInputStates => const Stream.empty();
}

class _Level extends SystemLevelHudController {
  static late _Level shown;

  @override
  SystemLevelHudState? build() {
    shown = this;
    return null;
  }

  void show() => state = const SystemLevelHudState(
    kind: SystemLevelHudKind.audio,
    level: 0.6,
    muted: false,
    limitReached: false,
    visible: true,
    revision: 1,
  );
}

class SceneWifi extends NetworkConnectivityController {
  SceneWifi({this.on = true, this.joined = true});

  /// The radio, and whether the first network is the one in use.
  final bool on;
  final bool joined;

  @override
  NetworkConnectivityState build() => NetworkConnectivityState(
    snapshot: NetworkSnapshot(
      serviceAvailable: true,
      wifiDeviceAvailable: true,
      wirelessHardwareEnabled: true,
      wirelessEnabled: on,
      status: NetworkConnectivityStatus.online,
      networks: [
        for (final (index, name) in ['Harbour', 'Harbour 5G', 'Cafe'].indexed)
          WifiNetwork(
            ssid: name,
            ssidBytes: name.codeUnits,
            security: index == 2 ? WifiSecurity.open : WifiSecurity.wpaPersonal,
            strength: 90 - 25 * index,
            frequency: 5200,
            devicePath: '/device',
            networkPath: '/network/$index',
            savedNetworkPath: index == 0 ? '/saved' : null,
            connected: joined && index == 0,
            available: true,
          ),
      ],
      activeNetworkPath: '/network/0',
      devicePath: '/device',
      lastScan: 1,
      radioPermission: NetworkPermission.allowed,
      controlPermission: NetworkPermission.allowed,
      modifyPermission: NetworkPermission.allowed,
    ),
    initializing: false,
    scanning: false,
    radioChanging: false,
    busyNetworks: const {},
  );
}

/// Two devices, the first connected.
class SceneBluetooth extends BluetoothController {
  SceneBluetooth({this.on = true, this.joined = true});

  /// The radio, and whether the first device is connected.
  final bool on;
  final bool joined;

  @override
  BluetoothState build() => BluetoothState(
    serviceAvailable: true,
    available: true,
    adapterName: 'phone',
    powered: on,
    discovering: false,
    pairable: true,
    devices: [
      for (final (index, name) in ['Headphones', 'Keyboard'].indexed)
        BluetoothDeviceInfo(
          objectPath: '/device/$index',
          adapterPath: '/adapter',
          address: '00:00:00:00:00:0$index',
          name: name,
          icon: 'audio-headset',
          connected: joined && index == 0,
          paired: true,
          trusted: true,
          blocked: false,
          servicesResolved: true,
          signalStrength: -50,
        ),
    ],
    initializing: false,
    refreshing: false,
    scanning: false,
    powerChanging: false,
    busyDevices: const {},
    pairingRequest: null,
  );
}

class _Catalog extends WidgetCatalogNotifier {
  @override
  Future<WidgetCatalogState> build() async => WidgetCatalogState(
    snapshot: WidgetCatalogSnapshot(
      fingerprint: '',
      providers: [
        WidgetProviderDescriptor(
          providerId: 'weather',
          generation: 1,
          widgets: [
            for (final (kind, label) in [('now', 'Now'), ('week', 'This week')])
              WidgetCatalogEntry(
                providerId: 'weather',
                kind: kind,
                appId: 'weather',
                appName: 'Weather',
                label: label,
                description: 'The weather where you are.',
                defaultWidth: 200,
                defaultHeight: 100,
                minWidth: 100,
                minHeight: 100,
                maxWidth: 400,
                maxHeight: 200,
                targetCols: 2,
                targetRows: 1,
                resizeAxes: 3,
                needsSetup: false,
                reconfigurable: false,
                previewKey: '',
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Future<void> reload({bool force = false}) async {}
}

final _widget = HomeGridItem.widget(
  instanceId: '1',
  providerId: 'weather',
  kind: 'now',
);

class _Home extends HomeGridController {
  @override
  Future<HomeGridState> build() async =>
      HomeGridState(slots: [null, null, null, null, _widget], pages: 1);
}

List<Object> _asked() => [denialBridgeProvider.overrideWithValue(_Bridge())];

HomeGridGeometry _geometry(Size size) => HomeGridGeometry.forViewport(
  Size(size.width, size.height - 200),
  inset: 22,
);

/// Home's sheet with [child] on it, risen.
Widget _homeSheet(HomeSheetPage page, Widget child) => HomeSheet(
  page: page,
  active: true,
  builder: (_, _) => child,
  aboveMenu: (_) => const SizedBox.shrink(),
  onClose: () {},
);

Future<void> _shown(WidgetTester tester, Size size, SurfaceProps props) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// An app that wants a password, or a PIN of [pinLength], after the
/// [fingerprint] it waits for first.
SurfaceScene verificationScene({int pinLength = 0, bool fingerprint = false}) =>
    (
      name: 'verification',
      overrides: () => [
        denialBridgeProvider.overrideWithValue(
          _Bridge(pinLength: pinLength, fingerprint: fingerprint),
        ),
      ],
      build: (size, props) => const UserVerificationSheet(),
      then: _shown,
    );

const _phone = Size(608, 1344);

final List<({SurfaceScene scene, Size size})> floatingScenes = [
  (
    size: _phone,
    scene: (
      name: 'volume',
      overrides: () => [systemLevelHudProvider.overrideWith(_Level.new)],
      build: (size, props) => const MobileVolumeHud(),
      then: (tester, size, props) async {
        _Level.shown.show();
        await _shown(tester, size, props);
      },
    ),
  ),
  (
    size: _phone,
    scene: (
      name: 'selection',
      overrides: _asked,
      build: (size, props) =>
          const Stack(children: [MobileSelectionOverlayLayer()]),
      then: _shown,
    ),
  ),
  (
    size: _phone,
    scene: (
      name: 'rotate',
      overrides: _asked,
      build: (size, props) => const Stack(children: [MobileRotateButton()]),
      then: _shown,
    ),
  ),
  (size: _phone, scene: verificationScene()),
  (
    size: _phone,
    scene: (
      name: 'widget-picker',
      overrides: () => [widgetCatalogProvider.overrideWith(_Catalog.new)],
      build: (size, props) => _homeSheet(
        HomeSheetPage.widgets,
        HomeWidgetPicker(
          geometry: _geometry(size),
          onSelect: (_) {},
          onSelectClock: (_) {},
        ),
      ),
      then: _shown,
    ),
  ),
  (
    size: _phone,
    scene: (
      name: 'home-menu',
      overrides: _asked,
      build: (size, props) => _homeSheet(
        HomeSheetPage.menu,
        HomeMenu(
          drawer: true,
          newAppsOnHome: false,
          keyboardOnOpen: false,
          showLabels: true,
          sharedBottomRow: false,
          onDrawer: (_) {},
          onNewAppsOnHome: (_) {},
          onKeyboardOnOpen: (_) {},
          onShowLabels: (_) {},
          onSharedBottomRow: (_) {},
          onOpenWidgets: () {},
        ),
      ),
      then: _shown,
    ),
  ),
  (
    size: _phone,
    scene: (
      name: 'resize',
      overrides: () => [homeGridControllerProvider.overrideWith(_Home.new)],
      build: (size, props) => HomeInteractionScope(
        interactions: props.interactions,
        child: HomeResizeFrame(
          geometry: () => _geometry(size),
          gridToLocal: (grid) => grid.translate(0, 100),
        ),
      ),
      then: (tester, size, props) async {
        props.interactions.resize.enter(4);
        await _shown(tester, size, props);
      },
    ),
  ),
  for (final (name, size, dialog) in const [
    ('wifi', deskSize, false),
    ('wifi-dialog', _phone, true),
  ])
    (
      size: size,
      scene: (
        name: name,
        overrides: () => [
          networkConnectivityProvider.overrideWith(SceneWifi.new),
        ],
        build: (size, props) =>
            WifiDetailSurface(onClose: () {}, quickSettings: dialog),
        then: _shown,
      ),
    ),
  (
    size: _phone,
    scene: (
      name: 'bluetooth-dialog',
      overrides: () => [bluetoothProvider.overrideWith(SceneBluetooth.new)],
      build: (size, props) => BluetoothDetailSurface(onClose: () {}),
      then: _shown,
    ),
  ),
];
