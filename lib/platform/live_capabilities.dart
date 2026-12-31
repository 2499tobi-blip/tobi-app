import 'dart:async';
import 'dart:typed_data';

import 'live_capabilities_stub.dart'
    if (dart.library.js_interop) 'live_capabilities_web.dart'
    if (dart.library.io) 'live_capabilities_io.dart';

class ScreenSnapshot {
  const ScreenSnapshot({
    this.imageBytes,
    this.screenText = '',
  });

  final Uint8List? imageBytes;
  final String screenText;
}

class DeviceCommandResult {
  const DeviceCommandResult({required this.success, required this.message});
  final bool success;
  final String message;
}

abstract interface class LiveCapabilities {
  bool get isScreenSharing;
  bool get isWakeListening;
  Stream<String> get wakeCommandStream;

  Future<bool> startScreenShare();
  Future<void> stopScreenShare();
  Future<ScreenSnapshot?> captureScreenSnapshot();

  Future<bool> startWakeWordListener();
  Future<void> stopWakeWordListener();

  Future<DeviceCommandResult> executeDeviceControl(String command);
  Future<DeviceCommandResult> setAlarm({
    required int hour,
    required int minute,
    String label = 'منبه توبي',
  });
  Future<DeviceCommandResult> setTimer({
    required int seconds,
    String label = 'مؤقت توبي',
  });

  Future<bool> openOverlayPermissionsIfNeeded();
  Future<bool> openAccessibilitySettings();
  Future<void> setNativeOverlayOrb(bool enabled);

  void dispose();
}

LiveCapabilities createPlatformLiveCapabilities() => createLiveCapabilitiesImpl();
