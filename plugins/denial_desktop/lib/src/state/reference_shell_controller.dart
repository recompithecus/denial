import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:denial_flutter_sdk/applications.dart'
    show homeWidgetRegionsProvider;
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/lifecycle.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/motion.dart' show ShellSprings;
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;

import 'app_deck.dart';
import 'phone_split.dart';
import 'reference_shell_state.dart';
import 'input_deck.dart';
import 'left_app.dart';
import 'opened_over.dart';
import 'osk_split.dart';
import 'over_lock_window.dart';
import 'phone_desk.dart';
import 'phone_desk_input.dart';
import 'reference_shell_metrics.dart';
import 'reference_shell_profile.dart';
import 'reference_input_layout_coordinator.dart';
import 'osk_app_scale.dart';
import 'osk_strip_halves.dart';

part 'reference_shell_apps.dart';
part 'reference_shell_split.dart';
part 'reference_shell_gestures.dart';
part 'reference_shell_panels.dart';

final referenceShellProvider =
    NotifierProvider<ReferenceShellController, ReferenceShellState>(
      ReferenceShellController.new,
    );

/// Owns the reference desktop/mobile presentation over the shared native state.
/// It never registers another native window callback or creates another bridge.
class ReferenceShellController extends Notifier<ReferenceShellState>
    with NotifierLifecycle<ReferenceShellState> {
  late ShellController _platform;
  Ref get _providers => ref;
  bool _active(int generation) => isBuildGenerationActive(generation);

  /// The bottom gesture's visual drag, axis-locked. It changes on every frame
  /// of a swipe, so the layers it moves listen to it directly and the shell
  /// state carries only its [ReferenceShellState.gesture] phase.
  ValueListenable<Offset> get gestureDrag => _gestureDrag;
  final _gestureDrag = ValueNotifier(Offset.zero);

  @override
  ReferenceShellState get state => super.state;

  /// The shade's position under the finger, from 0 closed to 1 open, while
  /// [ReferenceShellState.quickSettingsDragActive]. The shell state carries
  /// only [ReferenceShellState.quickSettingsDragged].
  ValueListenable<double> get quickSettingsDrag => _quickSettingsDrag;
  final _quickSettingsDrag = ValueNotifier(0.0);

  /// The keyboard panel's position under the finger, from 0 closed to 1 open,
  /// while [ReferenceShellState.edgePanelDragActive]. The shell state carries
  /// only [ReferenceShellState.edgePanelDragged].
  ValueListenable<double> get edgePanelDrag => _edgePanelDrag;
  final _edgePanelDrag = ValueNotifier(0.0);

  /// How far the mobile viewport is lifted above the open keyboard by the
  /// right-edge scroll strip, in logical pixels. Moving layers listen to it
  /// directly; the shell state carries only
  /// [ReferenceShellState.edgePanelScrollActive].
  ValueListenable<double> get edgePanelViewportScroll =>
      _edgePanelViewportScroll;
  final _edgePanelViewportScroll = ValueNotifier(0.0);

  /// The keyboard panel's current open fraction, from 0 closed to 1 open.
  double get edgePanelProgress =>
      state.edgePanelVisible ? 1.0 : _edgePanelDrag.value;

  /// The open apps as the bottom gesture, switching and recents move them.
  AppDeck get deck => _deck;
  late AppDeck _deck;

  /// A sideways swipe holds the row of apps.
  bool get holdsRow => _hold == _DeckHold.row;

  @override
  set state(ReferenceShellState value) {
    final previous = stateOrNull;
    final previousForeground = previous?.foregroundObjectId;
    final mobile =
        ref.read(effectiveShellPresentationProvider) ==
        ReferenceShellProfile.mobile;
    if (mobile) {
      _noteRecent(value);
    }
    super.state = value;
    if (mobile) {
      // However recents is left, its cards leave with it: whatever closes it
      // without moving the deck sends them home.
      if ((previous?.overviewVisible ?? false) &&
          !value.overviewVisible &&
          _deck.open.target > 0 &&
          !_deck.open.held) {
        _deck.homeward.settle(1, ShellSprings.appStrip);
      }
      _arrangeDeck();
      _minimizeLeftApp(previousForeground, value);
      final oldPair = previous?.activeSplit;
      if (oldPair != null && value.activeSplit == null) {
        final other = value.windowByObjectId(
          oldPair.pair.other(previousForeground!),
        );
        if (other != null &&
            !other.minimized &&
            other.objectId != value.foregroundObjectId) {
          _bridge.minimizeWindow(other);
        }
      }
    }
    // However a transition ends the gesture, an idle phase has no drag. The
    // drag follows the state, as its moving layers expect.
    if (value.gesture == GestureDragPhase.idle) {
      _gestureDrag.value = Offset.zero;
    }
    if (!value.quickSettingsDragged) {
      _quickSettingsDrag.value = 0.0;
    }
    if (!value.edgePanelDragged) {
      _edgePanelDrag.value = 0.0;
    }
  }

  /// Open apps from the one longest out of front to the one in front, or
  /// last there.
  final List<int> _recent = <int>[];

  void _noteRecent(ReferenceShellState next) {
    final open = next.deckAppsByObjectId;
    _recent.removeWhere((id) => !open.containsKey(id));
    final front = next.deckAppOf(next.foregroundObjectId);
    if (front != null &&
        open.containsKey(front) &&
        _recent.lastOrNull != front) {
      _recent
        ..remove(front)
        ..add(front);
    }
  }

  /// The open apps from least to most recently in front. Apps never in
  /// front come first, in the compositor's order.
  List<int> _recencyOrder() {
    final rank = {for (final (index, id) in _recent.indexed) id: index};
    final apps = [for (final window in state.deckApps) window.objectId];
    return [
      for (final id in apps)
        if (!rank.containsKey(id)) id,
      for (final id in _recent)
        if (state.deckAppsByObjectId.containsKey(id)) id,
    ];
  }

  /// Apps kept running behind a window opened over them, such as their
  /// dialog; see [leaveApps].
  Set<int> _heldBehind = const <int>{};

  /// On the phone, an app the user left, by going home or for another app,
  /// is minimized: Denial suspends it, stops its frames and keeps showing its
  /// last one. Recents alone leaves the app in front, as does the lock
  /// screen; focusing it again restores it. An app left for its own dialog
  /// runs on until the dialog is no longer in front. A phone or tablet shown
  /// as a desktop keeps its windows side by side, so nothing is minimized
  /// there.
  void _minimizeLeftApp(int? previous, ReferenceShellState next) {
    if (ref.read(effectiveShellPresentationProvider) !=
        ReferenceShellProfile.mobile) {
      _heldBehind = const <int>{};
      return;
    }
    final windows = next.openAppWindowsByObjectId;
    // A window the shell opened over an app counts as that app's dialog.
    final openedOver = ref.read(openedOverProvider);
    final left = leaveApps(
      previous: previous,
      front: next.foregroundObjectId,
      held: _heldBehind,
      parentOf: (id) =>
          windows[id]?.transientParentObjectId ?? openedOver?.parentOf(id),
    );
    _heldBehind = left.held;
    for (final id in left.minimize) {
      if (next.activeSplit?.pair.contains(id) ?? false) continue;
      final window = windows[id];
      if (window == null || window.minimized) continue;
      _bridge.minimizeWindow(window);
    }
  }

  int? _resumeSplit;

  @override
  ReferenceShellState build() {
    _bridge = ref.watch(denialBridgeProvider);
    final platform = ref.read(shellControllerProvider);
    _platform = ref.read(shellControllerProvider.notifier);
    _deck = ref.read(appDeckProvider);
    _deck.presenting.addListener(_deckPresentingChanged);
    _resetBuildFields();
    _automaticSoftwareKeyboard =
        ref.watch(referenceShellProfileProvider) ==
        ReferenceShellProfile.mobile;
    _buildGeneration = beginBuildGeneration();
    final generation = _buildGeneration;
    ref.listen<bool>(
      inputDeckProvider.select((deck) => deck.activeOutput != null),
      (_, active) {
        if (active && !state.locked) closeEdgePanel();
      },
    );
    ref.listen<ShellState>(shellControllerProvider, (_, next) {
      if (isBuildGenerationActive(generation)) _synchronizePlatform(next);
    });
    ref.listen<PhoneDeskLayout?>(phoneDeskProvider, (_, _) {
      if (isBuildGenerationActive(generation)) {
        _inputLayoutCoordinator.invalidate();
        _synchronizePlatform(ref.read(shellControllerProvider));
      }
    });
    ref.listen<ReferenceShellProfile>(effectiveShellPresentationProvider, (
      _,
      next,
    ) {
      if (!isBuildGenerationActive(generation)) return;
      if (next == ReferenceShellProfile.mobile) {
        state = state.copyWith(phoneLayout: true);
        final resume = _resumeSplit;
        _resumeSplit = null;
        if (resume != null &&
            (state.availableSplit?.pair.contains(resume) ?? false) &&
            !state.lockLayerVisible) {
          focusWindow(state.windowByObjectId(resume)!);
        }
        _noteRecent(state);
        _arrangeDeck();
      } else {
        _resumeSplit = state.activeSplit == null
            ? null
            : state.foregroundObjectId;
        state = state.copyWith(phoneLayout: false);
        _heldBehind = const <int>{};
      }
    });
    _textInputStateSubscription = _bridge.textInputStates.listen((input) {
      if (isBuildGenerationActive(generation)) _handleTextInputState(input);
    });
    ref.onDispose(() {
      _deck.presenting.removeListener(_deckPresentingChanged);
      _automaticSoftwareKeyboardCloseTimer?.cancel();
      _automaticSoftwareKeyboardCloseTimer = null;
      _launchRequestTimer?.cancel();
      _launchRequestTimer = null;
      _appSwitchOrderTimer?.cancel();
      _appSwitchOrderTimer = null;
      _gesturePillsTuckTimer?.cancel();
      _gesturePillsTuckTimer = null;
      unawaited(_textInputStateSubscription?.cancel());
      _textInputStateSubscription = null;
    });
    final initial = ReferenceShellState.initial(platform);
    final (phone, desk) = _splitByScreen(
      platform,
      previousPhone: platform,
      previousDesk: platform,
    );
    return initial.copyWith(
      platform: phone,
      desk: desk,
      phoneLayout:
          ref.read(effectiveShellPresentationProvider) ==
          ReferenceShellProfile.mobile,
    );
  }

  /// Splits the native windows between the phone and the desks while they
  /// share the session; otherwise both see them all. The phone keeps its own
  /// foreground while a desk window has the native focus, and a desk shows
  /// none while the phone has it.
  (ShellState, ShellState) _splitByScreen(
    ShellState next, {
    required ShellState previousPhone,
    required ShellState previousDesk,
  }) {
    final split = ref.read(phoneDeskProvider);
    if (split == null) return (next, next);
    final phoneWindows = <DenialWindow>[];
    final deskWindows = <DenialWindow>[];
    for (final window in next.windows) {
      (split.onDesk(window) ? deskWindows : phoneWindows).add(window);
    }
    final phoneLayers = <DenialWindow>[];
    final deskLayers = <DenialWindow>[];
    for (final surface in next.layerSurfaces) {
      (split.onDesk(surface) ? deskLayers : phoneLayers).add(surface);
    }
    final foreground = next.windowByObjectId(next.foregroundObjectId);
    final foregroundOnDesk = foreground != null && split.onDesk(foreground);
    // The phone's own app, while it is still on the phone.
    final phoneForeground =
        phoneWindows.any(
          (window) => window.objectId == previousPhone.foregroundObjectId,
        )
        ? previousPhone.foregroundObjectId
        : null;
    final phone = next.copyWith(
      windows: _sameWindows(previousPhone.windows, phoneWindows),
      layerSurfaces: _sameWindows(previousPhone.layerSurfaces, phoneLayers),
      foregroundObjectId: foregroundOnDesk
          ? phoneForeground
          : next.foregroundObjectId,
      clearForegroundObjectId: foregroundOnDesk && phoneForeground == null,
      // A desk window's activation is not the phone's.
      activationRevision: foregroundOnDesk
          ? previousPhone.activationRevision
          : next.activationRevision,
    );
    final desk = next.copyWith(
      windows: _sameWindows(previousDesk.windows, deskWindows),
      layerSurfaces: _sameWindows(previousDesk.layerSurfaces, deskLayers),
      clearForegroundObjectId: !foregroundOnDesk,
    );
    return (phone, desk);
  }

  /// [next], or [previous] when it holds the same windows, so listeners
  /// comparing identity see no change.
  static List<DenialWindow> _sameWindows(
    List<DenialWindow> previous,
    List<DenialWindow> next,
  ) {
    if (previous.length != next.length) return next;
    for (var index = 0; index < next.length; index++) {
      if (!identical(previous[index], next[index])) return next;
    }
    return previous;
  }

  /// Whether [window] sits on a desk beside the phone.
  bool _onDesk(DenialWindow window) =>
      ref.read(phoneDeskProvider)?.onDesk(window) ?? false;

  // Large enough that the vertical swipe tracks the finger across the whole
  // screen (the home/recents hero needs the real travel, not a capped value).
  static const double _gestureVisualDistance = 1600.0;
  static const double _gestureHorizontalVisualDistance = 4096.0;
  static const double _gestureAxisLockDistance = 14.0;
  static const double _gestureAxisLockRatio = 1.18;
  static const double _switchDistance = 82.0;
  static const double _switchFlickVelocity = 720.0;
  static const double _quickSettingsOpenDistance = 126.0;
  static const double _quickSettingsFlickVelocity = 520.0;
  static const double _edgePanelFlickVelocity = 400.0;
  static const Duration _launchRequestTimeout = Duration(seconds: 15);

  /// How long a quick-switch order outlives its last switch, as on Android.
  static const Duration _appSwitchOrderHold = Duration(seconds: 5);
  static const Duration _automaticSoftwareKeyboardCloseGrace = Duration(
    milliseconds: 24,
  );

  late DenialBridge _bridge;
  late int _buildGeneration;
  late ReferenceInputLayoutCoordinator _inputLayoutCoordinator;
  Offset _rawGestureDrag = Offset.zero;
  Offset _gestureLockOrigin = Offset.zero;
  _GestureAxis _gestureAxis = _GestureAxis.undecided;

  /// What the bottom gesture's finger holds of the deck.
  _DeckHold _hold = _DeckHold.none;

  /// The held lift began on an app, not on home.
  bool _holdFromApp = false;

  /// The row's ends for the finger that holds it.
  double _rowLow = 0;
  double _rowHigh = 0;

  /// The held lift caught the apps in visible motion, such as a card still
  /// opening or a switch still sliding: recents then opens around the app
  /// they were heading for.
  bool _liftCaught = false;

  /// Apps dismissed from recents whose windows have not closed yet.
  final Set<int> _dismissedIds = <int>{};
  bool _quickSettingsDragStartedOpen = false;
  bool _quickSettingsDragMoved = false;
  double _quickSettingsReleaseVelocity = 0;

  /// Vertical velocity, in logical pixels per second, with which the last
  /// open or close of the shade was released; zero when nothing was flung.
  /// The shade continues its settle spring from it.
  double get quickSettingsReleaseVelocity => _quickSettingsReleaseVelocity;

  bool _shadeOpensNotifications = false;

  bool? _shadeDragPage;

  /// The page a drag about to open the shade asks for: its notifications
  /// when [notifications], else its quick settings.
  void requestShadePage({required bool notifications}) =>
      _shadeDragPage = notifications;

  /// [requestShadePage]'s request, true for notifications, if one waits;
  /// asking clears it.
  bool? takeShadePageRequest() {
    final requested = _shadeDragPage;
    _shadeDragPage = null;
    return requested;
  }

  /// Whether the shade opening now asked for its notification page; asking
  /// clears it.
  bool takeNotificationPageRequest() {
    final requested = _shadeOpensNotifications;
    _shadeOpensNotifications = false;
    return requested;
  }

  double _gestureReleaseVelocity = 0;

  /// Vertical velocity, in logical pixels per second, with which the bottom
  /// gesture last opened recents or was cancelled; zero for other changes.
  /// Recents continues its settle spring from it.
  double get gestureReleaseVelocity => _gestureReleaseVelocity;
  bool _edgePanelDragStartedOpen = false;
  bool _edgePanelDragMoved = false;
  int? _edgePanelDismissalSerial;
  DenialTextInputState? _lastTextInput;
  int _nextLaunchRequestId = 1;
  Timer? _launchRequestTimer;
  Timer? _appSwitchOrderTimer;
  bool _automaticSoftwareKeyboard = false;

  /// The keyboard's own Super moves the focus: alone it opens the
  /// applications, with Tab it switches windows. The keyboard stays open
  /// across that, while it holds Super and this long after it lets go.
  static const Duration _keyboardSuperFocusHold = Duration(milliseconds: 500);
  bool _keyboardSuperHeld = false;
  final Stopwatch _keyboardSuperReleased = Stopwatch();

  void noteKeyboardSuper(bool held) {
    _keyboardSuperHeld = held;
    _keyboardSuperReleased.reset();
    if (held) {
      _keyboardSuperReleased.stop();
    } else {
      _keyboardSuperReleased.start();
    }
  }

  bool get _keyboardSuperMovesFocus =>
      _keyboardSuperHeld ||
      (_keyboardSuperReleased.isRunning &&
          _keyboardSuperReleased.elapsed < _keyboardSuperFocusHold);
  final Set<String> _legacyTextInputAppIds = <String>{};
  final Set<String> _backgroundLaunchAppIds = <String>{};
  Timer? _automaticSoftwareKeyboardCloseTimer;
  StreamSubscription<DenialTextInputState>? _textInputStateSubscription;

  /// How long gesture pills brought back over a full-screen app wait,
  /// untouched, before they step aside again.
  static const Duration _gesturePillsRevealTime = Duration(seconds: 3);
  Timer? _gesturePillsTuckTimer;

  void _resetBuildFields() {
    _lastTextInput = null;
    _edgePanelDismissalSerial = null;
    _automaticSoftwareKeyboardCloseTimer?.cancel();
    _automaticSoftwareKeyboardCloseTimer = null;
    unawaited(_textInputStateSubscription?.cancel());
    _textInputStateSubscription = null;
    _inputLayoutCoordinator = ReferenceInputLayoutCoordinator(_bridge);
    _rawGestureDrag = Offset.zero;
    _gestureLockOrigin = Offset.zero;
    _gestureAxis = _GestureAxis.undecided;
    _hold = _DeckHold.none;
    _liftCaught = false;
    _dismissedIds.clear();
    _recent.clear();
    _heldBehind = const <int>{};
    _quickSettingsDragStartedOpen = false;
    _quickSettingsDragMoved = false;
    _edgePanelDragStartedOpen = false;
    _edgePanelDragMoved = false;
    _edgePanelDrag.value = 0.0;
    _edgePanelViewportScroll.value = 0.0;
    _nextLaunchRequestId = 1;
    _launchRequestTimer = null;
    _appSwitchOrderTimer?.cancel();
    _appSwitchOrderTimer = null;
    _gesturePillsTuckTimer?.cancel();
    _gesturePillsTuckTimer = null;
    _legacyTextInputAppIds.clear();
    _backgroundLaunchAppIds.clear();
  }

  void _handleTextInputState(DenialTextInputState input) {
    final previous = _lastTextInput;
    _lastTextInput = input;
    if (previous != null &&
        previous.active == input.active &&
        previous.inputPanelVisible == input.inputPanelVisible &&
        previous.legacy == input.legacy &&
        previous.activationSerial == input.activationSerial) {
      return;
    }
    if (!_automaticSoftwareKeyboard) {
      return;
    }
    // Text fields on a desk take the desk's keyboard, never the phone's.
    if (state.desk.foregroundObjectId != null &&
        ref.read(phoneDeskProvider) != null) {
      return;
    }
    if (input.inputPanelVisible) {
      final foregroundAppId = AppLaunchRequest.normalizeAppId(
        state.foregroundWindow?.appId ?? '',
      );
      if (input.legacy && !_legacyTextInputAppIds.contains(foregroundAppId)) {
        closeEdgePanel();
        return;
      }
      _automaticSoftwareKeyboardCloseTimer?.cancel();
      _automaticSoftwareKeyboardCloseTimer = null;
      openEdgePanel();
    } else {
      // Flutter retires the old TextInputClient just before registering the
      // next one during a field-to-field focus transfer. Preserve the panel
      // across that short protocol gap; a replacement editor cancels this
      // close before any visible keyboard motion begins.
      _automaticSoftwareKeyboardCloseTimer?.cancel();
      _automaticSoftwareKeyboardCloseTimer = null;
      if (_keyboardSuperMovesFocus) {
        return;
      }
      final generation = _buildGeneration;
      _automaticSoftwareKeyboardCloseTimer = Timer(
        _automaticSoftwareKeyboardCloseGrace,
        () {
          _automaticSoftwareKeyboardCloseTimer = null;
          if (isBuildGenerationActive(generation) &&
              !_keyboardSuperMovesFocus) {
            closeEdgePanel();
          }
        },
      );
    }
  }

  void registerLegacyTextInputAppIds(Iterable<String> appIds) {
    _legacyTextInputAppIds.addAll(
      appIds
          .map(AppLaunchRequest.normalizeAppId)
          .where((identity) => identity.isNotEmpty),
    );
  }

  void lock() {
    _platform.lock();
  }

  /// Turns the screen off as the power button does: the compositor locks
  /// as it would for the button, and beside a desk only the phone goes dark.
  void blankDisplays() {
    _platform.blankDisplays();
  }

  void requestUnlock() {
    _platform.requestUnlock();
  }

  /// Moves an app from the phone to the first desk. It leaves the phone's
  /// deck; recents stays open for the next one.
  void moveToDesk(DenialWindow window) {
    final split = ref.read(phoneDeskProvider);
    if (split == null) return;
    _bridge.moveWindowToOutput(window, monitorId: split.desks.first.monitorId);
  }

  /// Brings an app from a desk to the phone, in front.
  void sendToPhone(DenialWindow window) {
    final split = ref.read(phoneDeskProvider);
    if (split == null) return;
    _bridge.moveWindowToOutput(window, monitorId: split.phone.monitorId);
  }

  void completeUnlockTransition() {
    if (state.locked || !state.lockLayerVisible) {
      return;
    }

    _inputLayoutCoordinator.invalidate();
    state = state.copyWith(lockLayerVisible: false);
  }

  ReferenceShellState _resetSecurePresentationState(
    ReferenceShellState current,
  ) {
    _endFingerGesture();
    _deck.halt();
    _quickSettingsDragStartedOpen = false;
    _quickSettingsDragMoved = false;
    _edgePanelDragStartedOpen = false;
    _edgePanelDragMoved = false;
    _edgePanelDrag.value = 0.0;
    _edgePanelViewportScroll.value = 0.0;
    _launchRequestTimer?.cancel();
    _launchRequestTimer = null;
    _appSwitchOrderTimer?.cancel();
    _appSwitchOrderTimer = null;

    return current.copyWith(
      lockLayerVisible: true,
      appSwitchOrder: const <int>[],
      overviewVisible: false,
      gesture: GestureDragPhase.idle,
      quickSettingsVisible: false,
      quickSettingsDragged: false,
      quickSettingsDragActive: false,
      edgePanelVisible: false,
      edgePanelDragged: false,
      edgePanelDragActive: false,
      edgePanelScrollActive: false,
      homeTransitionActive: false,
      clearLaunchingObjectId: true,
      clearLaunchRequest: true,
    );
  }

  void _synchronizePlatform(ShellState native) {
    final previous = state.platform;
    final (platform, desk) = _splitByScreen(
      native,
      previousPhone: previous,
      previousDesk: state.desk,
    );
    final windowsChanged =
        !identical(previous.windows, platform.windows) ||
        !identical(previous.layerSurfaces, platform.layerSurfaces);
    var next = state.copyWith(platform: platform, desk: desk);
    final pair = next.phoneSplit;
    if (pair != null &&
        pair.available(native.openAppWindowsByObjectId.containsKey) == null) {
      final front = next.foregroundObjectId;
      final survivor =
          next.phoneLayout &&
              front != null &&
              pair.contains(front) &&
              !platform.openAppWindowsByObjectId.containsKey(front)
          ? pair.other(front)
          : null;
      next = next.copyWith(clearPhoneSplit: true, foregroundObjectId: survivor);
    }
    if (next.splitSelection != null &&
        !platform.openAppWindowsByObjectId.containsKey(next.splitSelection)) {
      next = next.copyWith(clearSelection: true);
    }
    if (previous.locked != platform.locked) {
      next = _resetSecurePresentationState(next);
    }
    DenialWindow? launchWindowToFocus;
    if (windowsChanged) {
      (next, launchWindowToFocus) = _reconcileWindowSnapshotState(next);
    }
    if (previous.activationRevision != platform.activationRevision) {
      final window = platform.foregroundWindow;
      if (window != null) {
        next = _applyNativeWindowActivated(next, window.windowId);
      }
    }
    state = next;
    if (launchWindowToFocus != null) {
      _platform.focusWindow(launchWindowToFocus);
    }
  }

  (ReferenceShellState, DenialWindow?) _reconcileWindowSnapshotState(
    ReferenceShellState current,
  ) {
    var next = current;
    final open = next.openAppWindowsByObjectId;
    _dismissedIds.removeWhere((id) {
      if (open.containsKey(id)) return false;
      _deck.left(id);
      return true;
    });
    if (_deck.presenting.value) {
      _deck.reorder(_presentedOrder(next), ShellSprings.appStrip);
    }
    if (!_appSwitchOrderMatchesOpenApps(next)) {
      _appSwitchOrderTimer?.cancel();
      _appSwitchOrderTimer = null;
      if (next.appSwitchOrder.isNotEmpty) {
        next = next.copyWith(appSwitchOrder: const <int>[]);
      }
    }
    final request = next.launchRequest;
    final launchWindow = request == null
        ? null
        : _matchingLaunchWindow(next, next.windows, request);
    if (launchWindow != null) {
      final shouldActivate = next.launchingObjectId != launchWindow.objectId;
      // A gesture holding the opening card keeps holding it.
      next = next.copyWith(
        overviewVisible: false,
        quickSettingsDragActive: false,
        edgePanelVisible: false,
        edgePanelDragged: false,
        edgePanelDragActive: false,
        edgePanelScrollActive: false,
        foregroundObjectId: launchWindow.objectId,
        launchingObjectId: launchWindow.objectId,
      );
      return (next, shouldActivate ? launchWindow : null);
    }
    final clearForeground =
        next.foregroundObjectId != null &&
        next.windowByObjectId(next.foregroundObjectId) == null;
    final clearLaunching =
        next.launchingObjectId != null &&
        next.windowByObjectId(next.launchingObjectId) == null;
    if (clearForeground || clearLaunching) {
      next = next.copyWith(
        clearForegroundObjectId: clearForeground,
        clearLaunchingObjectId: clearLaunching,
      );
    }
    return (next, null);
  }

  DenialWindow? _matchingLaunchWindow(
    ReferenceShellState current,
    List<DenialWindow> windows,
    AppLaunchRequest request,
  ) {
    final boundObjectId = current.launchingObjectId;
    if (boundObjectId != null) {
      for (final window in windows) {
        if (window.objectId == boundObjectId && request.matchesWindow(window)) {
          return window;
        }
      }
    }

    for (final window in windows) {
      if (request.matchesWindow(window)) {
        return window;
      }
    }
    return null;
  }

  void publishInputLayout(
    Size viewSize,
    ShellInteractionSnapshot interactions, {
    double topInset = 0.0,
    bool force = false,
  }) {
    if (force) _inputLayoutCoordinator.invalidate();
    final split = ref.read(phoneDeskProvider);
    _inputLayoutCoordinator.publish(
      state: state,
      viewSize: viewSize,
      interactions: interactions,
      edgePanelProgress: edgePanelProgress,
      edgePanelViewportScroll: _edgePanelViewportScroll.value,
      topInset: topInset,
      appsMoving: _deck.presenting.value,
      resizeApps: ref.read(shellSettingsProvider).osk.resizeApps,
      splitKeyboard: ref.read(oskSplitProvider),
      stripOverHalves: ref.read(oskStripOverHalvesProvider),
      appScale: ref.read(oskAppScaleProvider),
      overLockWindow: ref.read(overLockWindowProvider),
      homeWidgetRegions: ref.read(homeWidgetRegionsProvider),
      sceneOrigin: split?.phoneRect.topLeft ?? Offset.zero,
      composer: split == null ? null : ref.read(phoneDeskInputComposerProvider),
    );
  }
}

enum _GestureAxis { undecided, horizontal, vertical }

enum _DeckHold { none, open, homeward, row }
