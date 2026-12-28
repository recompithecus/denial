/// Shared platform bridge, typed operation results and native events.
/// Protocol codecs and channel constants are available from wire.dart.
/// Obtain the existing bridge through denialBridgeProvider in state.dart.
library;

export 'src/platform/bridge/input_deck_client.dart' show InputDeckSnapshot;
export 'src/platform/bridge/system_command_arguments.dart'
    show SystemCommandArguments;
export 'src/platform/bridge/input_method_panel_client.dart'
    show DenialInputMethod, DenialInputMethodPanel;
export 'src/platform/bridge/plugin_pages_client.dart'
    show
        DenialPluginPageEvent,
        DenialPluginPageOutcome,
        DenialPluginPagePress,
        DenialPluginPagesRead;

export 'src/platform/authentication_protocol.dart'
    show AuthenticationPromptStyle;
export 'src/platform/denial_bridge.dart'
    show DenialBridge, DenialOutputControlException;
export 'src/platform/denial_screenshot_event.dart'
    show DenialScreenshotEvent, DenialScreenshotPending, DenialScreenshotSaved;
export 'src/platform/bridge/user_verification_client.dart'
    show
        DenialUserVerification,
        DenialUserVerificationEvent,
        DenialUserVerificationShown,
        DenialUserVerificationRejected,
        DenialUserVerificationOpened,
        DenialUserVerificationClosed;
export 'src/platform/denial_bridge_models.dart'
    show
        DenialCallVolume,
        DenialCallVolumeSnapshot,
        DenialRingVolume,
        DenialAudioDevice,
        DenialAudioState,
        DenialAudioStream,
        DenialBrightnessState,
        DenialFlashlightState,
        DenialLockCamera,
        DenialLockCameraPhase,
        DenialSettingsDocument,
        DenialShellAction,
        DenialShellActionEvent,
        DenialSoftwareDimmingState,
        DenialTextInputEnterAction,
        DenialTextInputState,
        DenialTextPrediction;
