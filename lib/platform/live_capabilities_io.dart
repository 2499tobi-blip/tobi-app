import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'live_capabilities.dart';

LiveCapabilities createLiveCapabilitiesImpl() => _IoLiveCapabilities();

class _IoLiveCapabilities implements LiveCapabilities {
  static const _channel = MethodChannel('tobi/device_control');
  bool _wakeActive = false;
  final _wakeController = StreamController<String>.broadcast();

  _IoLiveCapabilities() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWakeDetected') {
        final cmd = (call.arguments as String?) ?? '';
        if (!_wakeController.isClosed) {
          _wakeController.add(cmd);
        }
      }
    });
  }

  @override
  bool get isScreenSharing => false;

  @override
  bool get isWakeListening => _wakeActive;

  @override
  Stream<String> get wakeCommandStream => _wakeController.stream;

  @override
  Future<bool> startScreenShare() async => Platform.isAndroid;

  @override
  Future<void> stopScreenShare() async {}

  @override
  Future<ScreenSnapshot?> captureScreenSnapshot() async {
    if (!Platform.isAndroid) return null;
    try {
      final text = await _channel.invokeMethod<String>('readScreenContext') ?? '';
      return ScreenSnapshot(screenText: text);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> startWakeWordListener() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('startWakeService') ?? false;
      _wakeActive = ok;
      return ok;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stopWakeWordListener() async {
    _wakeActive = false;
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopWakeService');
    } catch (_) {}
  }

  @override
  Future<DeviceCommandResult> executeDeviceControl(String command) async {
    if (!Platform.isAndroid) {
      return const DeviceCommandResult(
        success: false,
        message: 'غير متاح على هذا النظام.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'deviceControl',
        {'command': command},
      );
      final ok = raw?['success'] == true;
      final msg = raw?['message'] as String? ?? 'تم تنفيذ الأمر.';
      return DeviceCommandResult(success: ok, message: msg);
    } on PlatformException catch (e) {
      return DeviceCommandResult(success: false, message: e.message ?? 'تعذر التنفيذ.');
    }
  }

  @override
  Future<DeviceCommandResult> setAlarm({
    required int hour,
    required int minute,
    String label = 'منبه توبي',
  }) async {
    if (!Platform.isAndroid) {
      return const DeviceCommandResult(
        success: false,
        message: 'غير متاح على هذا النظام.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'setAlarm',
        {'hour': hour, 'minute': minute, 'label': label},
      );
      return DeviceCommandResult(
        success: raw?['success'] == true,
        message: raw?['message'] as String? ?? 'تم فتح المنبه.',
      );
    } catch (e) {
      return DeviceCommandResult(success: false, message: 'تعذر ضبط المنبه: $e');
    }
  }

  @override
  Future<DeviceCommandResult> setTimer({
    required int seconds,
    String label = 'مؤقت توبي',
  }) async {
    if (!Platform.isAndroid) {
      return const DeviceCommandResult(success: false, message: 'متاح على أندرويد.');
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'setTimer',
        {'seconds': seconds, 'label': label},
      );
      return DeviceCommandResult(
        success: raw?['success'] == true,
        message: raw?['message'] as String? ?? 'تم ضبط المؤقت.',
      );
    } catch (e) {
      return DeviceCommandResult(success: false, message: 'تعذر ضبط المؤقت: $e');
    }
  }

  @override
  Future<bool> openOverlayPermissionsIfNeeded() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openAccessibilitySettings() async {
    if (!Platform.isAndroid) return false;
    try {
      await _channel.invokeMethod<void>('openAccessibilitySettings');
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> setNativeOverlayOrb(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>(enabled ? 'startOverlayOrb' : 'stopOverlayOrb');
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(stopWakeWordListener());
    unawaited(_wakeController.close());
  }
}
