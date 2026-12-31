import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Automatically detects and adapts display refresh rates based on the actual
/// phone hardware (`supportedModes` reported by Android via `tobi/display_rate`):
/// - 60Hz phones: locked cleanly at native 60Hz.
/// - 90Hz phones: scales automatically between 60Hz (idle) and 90Hz (active).
/// - 120Hz / LTPO phones: scales automatically across device min..120Hz (down to 30Hz idle).
/// Users can also select a preferred target rate (Auto / 30 / 60 / 90 / 120Hz) in Settings.
class DisplayRateController extends ChangeNotifier {
  DisplayRateController._();

  static final DisplayRateController instance = DisplayRateController._();

  static const _channel = MethodChannel('tobi/display_rate');
  static const _manualRatePrefKey = 'tobi.display-rate-manual-hz';

  List<double> _supportedRates = const [30.0, 60.0, 90.0, 120.0];
  String _deviceModel = '';
  double _deviceMinHz = 30.0;
  double _deviceMaxHz = 120.0;
  double _currentRateHz = 120.0;
  double? _manualRateHz;
  bool _isHighActive = true;
  Timer? _idleTimer;

  List<double> get supportedRates => _supportedRates;
  String get deviceModel => _deviceModel;
  double get minRateHz => _deviceMinHz;
  double get maxRateHz => _deviceMaxHz;
  double get currentRateHz => _currentRateHz;
  double? get manualRateHz => _manualRateHz;
  bool get isAutoMode => _manualRateHz == null;
  bool get isHighActive => _isHighActive;
  bool get isAdaptiveDevice =>
      _manualRateHz == null && (_deviceMaxHz - _deviceMinHz).abs() >= 1.0;

  List<double> get availableSelectableRates {
    final defaults = <double>{30.0, 60.0, 90.0, 120.0, ..._supportedRates};
    final filtered = defaults
        .where((r) => r >= 30.0 && r <= 120.0)
        .map((r) => r.roundToDouble())
        .toSet()
        .toList()
      ..sort();
    return filtered;
  }

  String get rangeSummary {
    final prefix = _deviceModel.isNotEmpty ? '$_deviceModel • ' : '';
    if (_manualRateHz != null) {
      return '$prefixمضبوط يدوياً على ${_manualRateHz!.round()}Hz';
    }
    final minLabel = _deviceMinHz.round();
    final maxLabel = _deviceMaxHz.round();
    if (minLabel == maxLabel) {
      return '$prefixتلقائي (${maxLabel}Hz حسب نوع الهاتف)';
    }
    return '$prefixتلقائي ($minLabel – ${maxLabel}Hz حسب نوع الهاتف)';
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_manualRatePrefKey);
      if (saved != null && saved >= 30.0 && saved <= 120.0) {
        _manualRateHz = saved;
      }
    } catch (_) {}

    await _syncPlatform(active: true, fetchCapabilities: true);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _syncPlatform(active: true, fetchCapabilities: false);
      if (isAdaptiveDevice) {
        _scheduleIdleStepDown();
      }
    } else {
      _currentRateHz = _manualRateHz ?? _deviceMaxHz;
    }
    notifyListeners();
  }

  /// Switches between adaptive automatic refresh (`null`) and a locked target Hz (30..120).
  Future<void> setRefreshRateMode(double? rateHz) async {
    _idleTimer?.cancel();
    _manualRateHz = rateHz?.clamp(30.0, 120.0).toDouble();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_manualRateHz == null) {
        await prefs.remove(_manualRatePrefKey);
      } else {
        await prefs.setDouble(_manualRatePrefKey, _manualRateHz!);
      }
    } catch (_) {}
    _isHighActive = true;
    await _syncPlatform(active: true);
    notifyListeners();
    if (isAdaptiveDevice) {
      _scheduleIdleStepDown();
    }
  }

  /// Applies hardware-matched bounds explicitly (useful in tests or platform probes).
  Future<void> applyHardwareProfile({
    required double minHz,
    required double maxHz,
    String deviceModel = '',
    List<double>? supportedRates,
  }) async {
    _idleTimer?.cancel();
    _manualRateHz = null;
    _deviceMinHz = minHz.clamp(30.0, 120.0).toDouble();
    _deviceMaxHz = maxHz.clamp(_deviceMinHz, 120.0).toDouble();
    _deviceModel = deviceModel.trim();
    if (supportedRates != null && supportedRates.isNotEmpty) {
      _supportedRates = List<double>.unmodifiable(supportedRates);
    }
    _isHighActive = true;
    _currentRateHz = _deviceMaxHz;
    await _syncPlatform(active: true);
    notifyListeners();
    if (isAdaptiveDevice) {
      _scheduleIdleStepDown();
    }
  }

  /// Called on pointer touch, page swipe, scroll, or route transitions so
  /// adaptive devices boost immediately to their native peak refresh rate.
  void notifyInteraction() {
    if (!isAdaptiveDevice) return;
    if (!_isHighActive) {
      _isHighActive = true;
      _currentRateHz = _deviceMaxHz;
      unawaited(_syncPlatform(active: true));
      notifyListeners();
    }
    _scheduleIdleStepDown();
  }

  void _scheduleIdleStepDown() {
    _idleTimer?.cancel();
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        !isAdaptiveDevice) {
      return;
    }
    _idleTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!isAdaptiveDevice) return;
      _isHighActive = false;
      _currentRateHz = _deviceMinHz;
      unawaited(_syncPlatform(active: false));
      notifyListeners();
    });
  }

  void cancelPendingTimers() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  Future<void> _syncPlatform({
    required bool active,
    bool fetchCapabilities = false,
  }) async {
    final effectiveMin = _manualRateHz ?? _deviceMinHz;
    final effectiveMax = _manualRateHz ?? _deviceMaxHz;
    _currentRateHz = active ? effectiveMax : effectiveMin;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final method = fetchCapabilities ? 'getDisplayInfo' : 'setRefreshProfile';
      final result = await _channel.invokeMapMethod<String, dynamic>(
        method,
        fetchCapabilities
            ? null
            : <String, dynamic>{
                'minHz': effectiveMin,
                'maxHz': effectiveMax,
                'active': active,
              },
      );
      if (result != null) {
        final model = result['deviceModel'];
        if (model is String && model.trim().isNotEmpty) {
          _deviceModel = model.trim();
        }
        final rates = result['supportedRates'];
        if (rates is List && rates.isNotEmpty) {
          _supportedRates = rates
              .whereType<num>()
              .map((n) => n.toDouble())
              .toList(growable: false);
        }
        final minRate = result['minRate'];
        if (minRate is num) {
          _deviceMinHz = minRate.toDouble().clamp(30.0, 120.0);
        }
        final maxRate = result['maxRate'];
        if (maxRate is num) {
          _deviceMaxHz = maxRate.toDouble().clamp(_deviceMinHz, 120.0);
        }
        final current = result['currentRate'];
        if (current is num && _manualRateHz == null) {
          _currentRateHz = current.toDouble();
        }
      }
    } catch (_) {
      // Non-Android / unit tests safely keep local state target.
    }
  }
}
