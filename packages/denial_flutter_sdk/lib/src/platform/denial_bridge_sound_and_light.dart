part of 'denial_bridge.dart';

/// Sound, screen brightness and the flashlight: [DenialBridge]'s
/// pass-throughs to its audio, brightness and flashlight clients.
mixin _DenialBridgeSoundAndLight {
  BridgeAudioClient get _audio;
  BridgeBrightnessClient get _brightness;
  BridgeFlashlightClient get _flashlight;

  Stream<DenialCallVolume> get callVolumes => _audio.callVolumes;
  DenialCallVolumeSnapshot? get currentCallVolume => _audio.currentCallVolume;
  Stream<DenialCallVolumeSnapshot> get callVolumeSnapshots =>
      _audio.callVolumeSnapshots;
  Stream<DenialRingVolume> get ringVolumes => _audio.ringVolumes;
  Stream<DenialRingVolume> get alarmVolumes => _audio.alarmVolumes;
  Stream<DenialAudioState> get audioStates => _audio.audioStates;

  Stream<List<DenialAudioStream>> get audioStreamStates =>
      _audio.audioStreamStates;

  Stream<List<DenialAudioDevice>> get audioDeviceStates =>
      _audio.audioDeviceStates;

  Stream<DenialBrightnessState> get brightnessStates =>
      _brightness.brightnessStates;

  Stream<DenialSoftwareDimmingState> get softwareDimmingStates =>
      _brightness.softwareDimmingStates;

  Stream<DenialFlashlightState> get flashlightStates =>
      _flashlight.flashlightStates;

  Future<DenialFlashlightState?> readFlashlight() =>
      _flashlight.readFlashlight();

  bool setFlashlight({required bool on, double? level}) =>
      _flashlight.setFlashlight(on: on, level: level);

  bool toggleFlashlight() => _flashlight.toggleFlashlight();

  bool requestBrightness({required int monitorId, required String connector}) =>
      _brightness.requestBrightness(monitorId: monitorId, connector: connector);

  Future<double?> readBrightnessLevel({
    required int monitorId,
    required String connector,
  }) => _brightness.readBrightnessLevel(
    monitorId: monitorId,
    connector: connector,
  );

  bool setBrightness({
    required int monitorId,
    required String connector,
    required double level,
  }) => _brightness.setBrightness(
    monitorId: monitorId,
    connector: connector,
    level: level,
  );

  Future<double?> readSoftwareDimmingLevel({required int monitorId}) =>
      _brightness.readSoftwareDimmingLevel(monitorId: monitorId);

  bool setSoftwareDimming({required int monitorId, required double level}) =>
      _brightness.setSoftwareDimming(monitorId: monitorId, level: level);

  Future<double?> readAudioLevel() => _audio.readAudioLevel();

  void setCallVolume(int step) => _audio.setCallVolume(step);

  void readCallVolume() => _audio.readCallVolume();

  void setAnyCallVolume(int step) => _audio.setAnyCallVolume(step);

  void setRingVolume(int percent) => _audio.setRingVolume(percent);

  void setAlarmVolume(int percent) => _audio.setAlarmVolume(percent);

  void setAudioLevel(int percent, {required int requestSerial}) =>
      _audio.setAudioLevel(percent, requestSerial: requestSerial);

  void requestAudioStreams() => _audio.requestAudioStreams();

  void setAudioStreamLevel(int streamId, int percent) =>
      _audio.setAudioStreamLevel(streamId, percent);

  void requestAudioDevices() => _audio.requestAudioDevices();

  void setAudioDevice(String name) => _audio.setAudioDevice(name);

  void setAudioMuted(AudioMuteTarget target, bool muted, {int streamId = 0}) =>
      _audio.setMuted(target, muted, streamId: streamId);

  void setAudioStreamDevice(int streamId, String name) =>
      _audio.setStreamDevice(streamId, name);

  Stream<AudioInputState> get audioInputs => _audio.inputs;

  void requestAudioInputs() => _audio.requestInputs();

  void setAudioInputDevice(String name) => _audio.setInputDevice(name);

  void setAudioInputLevel(int percent) => _audio.setInputLevel(percent);
}
