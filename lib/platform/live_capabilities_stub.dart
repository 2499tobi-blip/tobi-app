import 'live_capabilities.dart';

LiveCapabilities createLiveCapabilitiesImpl() => _StubLiveCapabilities();

class _StubLiveCapabilities implements LiveCapabilities {
  @override
  bool get isScreenSharing => false;

  @override
  bool get isWakeListening => false;

  @override
  Stream<String> get wakeCommandStream => const Stream.empty();

  @override
  Future<bool> startScreenShare() async => false;

  @override
  Future<void> stopScreenShare() async {}

  @override
  Future<ScreenSnapshot?> captureScreenSnapshot() async => null;

  @override
  Future<bool> startWakeWordListener() async => false;

  @override
  Future<void> stopWakeWordListener() async {}

  @override
  Future<DeviceCommandResult> executeDeviceControl(String command) async =>
      const DeviceCommandResult(success: false, message: 'غير مدعوم على هذه المنصة.');

  @override
  Future<DeviceCommandResult> setAlarm({
    required int hour,
    required int minute,
    String label = 'منبه توبي',
  }) async =>
      const DeviceCommandResult(success: false, message: 'غير مدعوم.');

  @override
  Future<DeviceCommandResult> setTimer({
    required int seconds,
    String label = 'مؤقت توبي',
  }) async =>
      const DeviceCommandResult(success: false, message: 'غير مدعوم.');

  @override
  Future<bool> openOverlayPermissionsIfNeeded() async => false;

  @override
  Future<bool> openAccessibilitySettings() async => false;

  @override
  Future<void> setNativeOverlayOrb(bool enabled) async {}

  @override
  void dispose() {}
}
