part of 'protected_scenes.dart';

/// A finger that stays on [words].
Future<void> _holdWords(WidgetTester tester, String words) async {
  final finger = await tester.startGesture(
    tester.getCenter(find.text(words).first),
  );
  holdPointer(finger.cancel);
  await tester.pump(const Duration(milliseconds: 300));
}

/// A mouse that stays on [words], its button down.
Future<void> _pointAt(WidgetTester tester, String words) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  final at = tester.getCenter(find.text(words).first);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(at);
  await mouse.down(at);
  holdPointer(() async {
    await mouse.cancel();
    await mouse.removePointer();
  });
  await tester.pump(const Duration(milliseconds: 300));
}

/// The letter [key] held until its accents show.
Future<void> _hold(WidgetTester tester, String key) async {
  final cap = find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        widget.properties.label?.toLowerCase() == key,
  );
  final finger = await tester.startGesture(tester.getCenter(cap.first));
  holdPointer(finger.cancel);
  await tester.pump(const Duration(milliseconds: 700));
}

class _WifiTrouble extends SceneWifi {
  @override
  NetworkConnectivityState build() {
    final own = super.build();
    final snapshot = own.snapshot;
    return NetworkConnectivityState(
      snapshot: NetworkSnapshot(
        serviceAvailable: true,
        wifiDeviceAvailable: true,
        wirelessHardwareEnabled: true,
        wirelessEnabled: true,
        status: snapshot.status,
        networks: snapshot.networks,
        activeNetworkPath: snapshot.activeNetworkPath,
        devicePath: snapshot.devicePath,
        lastScan: 1,
        radioPermission: NetworkPermission.authenticationRequired,
        controlPermission: NetworkPermission.allowed,
        modifyPermission: NetworkPermission.denied,
        signInUri: 'http://portal.example',
      ),
      initializing: false,
      scanning: false,
      radioChanging: false,
      busyNetworks: const {},
      error: 'failed',
    );
  }
}

class _BluetoothTrouble extends SceneBluetooth {
  @override
  BluetoothState build() {
    final own = super.build();
    return own.copyWith(
      error: 'failed',
      devices: [
        ...own.devices,
        // Without a name, which the list leaves out until it is asked.
        const BluetoothDeviceInfo(
          objectPath: '/device/9',
          adapterPath: '/adapter',
          address: '00:00:00:00:00:09',
          name: '00:00:00:00:00:09',
          named: false,
          icon: '',
          connected: false,
          paired: false,
          trusted: false,
          blocked: false,
          servicesResolved: false,
          signalStrength: -80,
        ),
      ],
    );
  }
}

class _BluetoothPairing extends SceneBluetooth {
  @override
  BluetoothState build() {
    final own = super.build();
    return BluetoothState(
      serviceAvailable: true,
      available: true,
      adapterName: own.adapterName,
      powered: true,
      discovering: false,
      pairable: true,
      devices: own.devices,
      initializing: false,
      refreshing: false,
      scanning: false,
      powerChanging: false,
      busyDevices: const {},
      pairingRequest: const BluetoothPairingRequest(
        id: 1,
        kind: BluetoothPairingRequestKind.confirmation,
        devicePath: '/device/1',
        address: '00:00:00:00:00:01',
        deviceName: 'Keyboard',
        passkey: 456789,
      ),
    );
  }
}

class _BluetoothOff extends SceneBluetooth {
  @override
  BluetoothState build() => BluetoothState(
    serviceAvailable: true,
    available: true,
    adapterName: 'phone',
    powered: false,
    discovering: false,
    pairable: true,
    devices: const [],
    initializing: false,
    refreshing: false,
    scanning: false,
    powerChanging: false,
    busyDevices: const {},
    pairingRequest: null,
  );
}

SurfaceScene _bluetooth(
  BluetoothController Function() state, {
  required bool desk,
}) => (
  name: 'bluetooth',
  overrides: () => [bluetoothProvider.overrideWith(state)],
  then: null,
  build: (size, props) => ProviderScope(
    overrides: [
      if (desk)
        effectiveShellPresentationProvider.overrideWithValue(
          ReferenceShellProfile.desktop,
        ),
    ],
    child: BluetoothDetailSurface(onClose: () {}),
  ),
);

class _PowerTrouble extends SessionPowerController {
  @override
  SessionPowerState build() => SessionPowerState(
    initialized: true,
    snapshot: LogindSnapshot(
      serviceAvailable: false,
      capabilities: const {},
      inhibitors: const [],
    ),
    busyAction: null,
    confirmationAction: null,
    error: 'failed',
  );

  @override
  Future<void> refresh() async {}
}

SurfaceScene _wifiTrouble({required bool desk}) => (
  name: 'wifi',
  overrides: () => [networkConnectivityProvider.overrideWith(_WifiTrouble.new)],
  then: null,
  build: (size, props) =>
      WifiDetailSurface(onClose: () {}, quickSettings: !desk),
);

const _candidates = DenialInputMethodPanel(
  candidates: ['你好', '你', '拟好'],
  cursor: 0,
  next: true,
  previous: true,
  preedit: 'nihao',
);

/// What the surfaces above show when something is asked, wrong or missing.
final protectedStates =
    <String, (SurfaceScene, Size, Future<void> Function(WidgetTester)?)>{
      'an empty PIN pad': (pinScene(), protectedPhone, null),
      for (final word in ['Allow', 'Deny']) ...{
        'a prompt on the phone, $word held': (
          _prompt(phone: true),
          protectedPhone,
          (tester) => _holdWords(tester, word),
        ),
        'a prompt, $word under a pointer': (
          _prompt(phone: false),
          protectedPhone,
          (tester) => _pointAt(tester, word),
        ),
      },
      for (final (scene, word) in [
        ('wifi-dialog', 'Harbour'),
        ('wifi-dialog', 'Harbour 5G'),
        ('bluetooth-dialog', 'Headphones'),
        ('bluetooth-dialog', 'Keyboard'),
      ])
        '$word on the phone, held': (
          _named(floatingScenes, scene),
          protectedPhone,
          (tester) => _holdWords(tester, word),
        ),
      for (final word in ['Harbour', 'Harbour 5G'])
        '$word on the desk, under a pointer': (
          _named(floatingScenes, 'wifi'),
          deskSize,
          (tester) => _pointAt(tester, word),
        ),
      for (final word in ['Headphones', 'Keyboard'])
        '$word on the desk, under a pointer': (
          _bluetoothOnTheDesk,
          deskSize,
          (tester) => _pointAt(tester, word),
        ),
      for (final (page, name) in [
        (SetupPage.recovery, 'offers a recovery key'),
        (SetupPage.key, 'shows the recovery key'),
        (SetupPage.fingers, 'asks for a finger'),
        (SetupPage.touching, 'reads a finger'),
        (SetupPage.touched, 'has read a finger'),
        (SetupPage.greeting, 'greets'),
      ])
        'setup $name': (setupScene(page), protectedPhone, null),
      'the recovery key on a low screen': (
        setupScene(SetupPage.key),
        const Size(640, 480),
        null,
      ),
      'a password refused': (
        pinScene(password: true, over: true, wrong: 'Wrong password'),
        protectedPhone,
        null,
      ),
      'an app that waits for a finger': (
        verificationScene(pinLength: 6, fingerprint: true),
        protectedPhone,
        null,
      ),
      'the PIN before the home is open': (
        (
          name: 'encrypted',
          overrides: () => pinScene().overrides(),
          then: null,
          build: (size, props) => EncryptedHomeUnlock(unlocked: () {}),
        ),
        protectedPhone,
        null,
      ),
      'setup\'s first page': (
        _named(flowScenes, 'setup'),
        protectedPhone,
        null,
      ),
      'setup\'s passwords, not the same': (
        _named(flowScenes, 'setup'),
        protectedPhone,
        (tester) => _passwords(tester, same: false),
      ),
      'setup\'s PIN': (
        _named(flowScenes, 'setup'),
        protectedPhone,
        (tester) => _passwords(tester, same: true),
      ),
      'the shade\'s way to the power menu': (
        (
          name: 'actions',
          overrides: () => const [],
          then: null,
          build: (size, props) => Center(
            child: ShadeActions(
              onOpenSettings: () {},
              onEdit: () {},
              onSave: () {},
              onOpenPower: () {},
            ),
          ),
        ),
        protectedPhone,
        null,
      ),
      'the desk\'s power menu in trouble': (
        (
          name: 'power',
          overrides: () => [
            sessionPowerProvider.overrideWith(_PowerTrouble.new),
          ],
          then: null,
          build: (size, props) => ShellTrustedControls(
            child: Builder(
              builder: (context) => ColoredBox(
                color: context.shellColors.panelBackground,
                child: PowerSessionContent(onClose: () {}),
              ),
            ),
          ),
        ),
        deskSize,
        null,
      ),
      'the desk\'s question before it powers off': (
        _named(deskScenes, 'power-session'),
        deskSize,
        (tester) async {
          await tester.tap(find.text('Power off').last);
          await tester.pump(const Duration(seconds: 1));
        },
      ),
      for (final desk in [false, true]) ...{
        'Bluetooth in trouble, ${desk ? 'desk' : 'phone'}': (
          _bluetooth(_BluetoothTrouble.new, desk: desk),
          desk ? deskSize : protectedPhone,
          null,
        ),
        'Bluetooth that asks, ${desk ? 'desk' : 'phone'}': (
          _bluetooth(_BluetoothPairing.new, desk: desk),
          desk ? deskSize : protectedPhone,
          null,
        ),
        'Bluetooth off, ${desk ? 'desk' : 'phone'}': (
          _bluetooth(_BluetoothOff.new, desk: desk),
          desk ? deskSize : protectedPhone,
          null,
        ),
        'Wi-Fi in trouble, ${desk ? 'desk' : 'phone'}': (
          _wifiTrouble(desk: desk),
          desk ? deskSize : protectedPhone,
          null,
        ),
      },
      'a capture\'s actions': (captureScene, protectedPhone, null),
      for (final hidden in [false, true])
        'a capture\'s private details, ${hidden ? 'hidden' : 'found'}': (
          privateCaptureScene(hidden: hidden),
          protectedPhone,
          null,
        ),
      'a capture\'s Delete under a finger': (
        captureScene,
        protectedPhone,
        (tester) => _holdWords(tester, 'Delete'),
      ),
      for (final shape in ShellKeyboardShape.values) ...{
        'the ${shape.name} keyboard\'s accents': (
          // The held key's balloon would lie over the terminal row.
          keyboardScene(shape, shortcuts: false),
          protectedPhone,
          (tester) => _hold(tester, 'e'),
        ),
        'the ${shape.name} keyboard with something to paste': (
          // The terminal row takes the strip this chip is in.
          keyboardScene(shape, shortcuts: false, clipboard: 'Dinner at seven'),
          protectedPhone,
          null,
        ),
        'the ${shape.name} keyboard with candidates': (
          keyboardScene(shape, candidates: _candidates),
          protectedPhone,
          null,
        ),
      },
    };
