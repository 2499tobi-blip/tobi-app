import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'font_catalog.dart';

/// App-wide persisted preferences for UI language (Arabic / English),
/// appearance mode (Dark Mode / Light Mode), and custom Arabic/English fonts.
class AppPreferencesController extends ChangeNotifier {
  AppPreferencesController._();

  static final AppPreferencesController instance = AppPreferencesController._();

  static const String _lightModeKey = 'tobi.prefs.light-mode';
  static const String _languageKey = 'tobi.prefs.language';
  static const String _arabicFontKey = 'tobi.prefs.arabic-font';
  static const String _englishFontKey = 'tobi.prefs.english-font';
  static const String _fontScaleKey = 'tobi.prefs.font-scale';
  static const String _compactMessagesKey = 'tobi.prefs.compact-messages';

  bool _isLightMode = false;
  String _languageCode = 'ar';
  String _arabicFontFamily = TobiFontCatalog.defaultArabicFontFamily;
  String _englishFontFamily = TobiFontCatalog.defaultEnglishFontFamily;
  double _fontScale = 1.0;
  bool _compactMessages = false;
  bool _loaded = false;

  bool get isLightMode => _isLightMode;
  bool get isDarkMode => !_isLightMode;
  ThemeMode get themeMode => _isLightMode ? ThemeMode.light : ThemeMode.dark;
  String get languageCode => _languageCode;
  bool get isEnglish => _languageCode == 'en';
  bool get isArabic => _languageCode != 'en';
  Locale get locale => Locale(_languageCode);
  TextDirection get textDirection =>
      isEnglish ? TextDirection.ltr : TextDirection.rtl;

  String get arabicFontFamily => _arabicFontFamily;
  String get englishFontFamily => _englishFontFamily;
  double get fontScale => _fontScale;
  bool get compactMessages => _compactMessages;
  String get activeFontFamily =>
      isEnglish ? _englishFontFamily : _arabicFontFamily;
  List<String> get activeFontFallback => isEnglish
      ? [_arabicFontFamily, 'NotoSansArabic']
      : [_englishFontFamily, 'NotoSansArabic'];

  String tr(String ar, String en) => isEnglish ? en : ar;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _isLightMode = prefs.getBool(_lightModeKey) ?? false;
      final savedLang = prefs.getString(_languageKey);
      if (savedLang == 'en' || savedLang == 'ar') {
        _languageCode = savedLang!;
      }
      final savedArFont = prefs.getString(_arabicFontKey);
      if (savedArFont != null &&
          TobiFontCatalog.arabicFonts.any((f) => f.family == savedArFont)) {
        _arabicFontFamily = savedArFont;
      }
      final savedEnFont = prefs.getString(_englishFontKey);
      if (savedEnFont != null &&
          TobiFontCatalog.englishFonts.any((f) => f.family == savedEnFont)) {
        _englishFontFamily = savedEnFont;
      }
      final savedScale = prefs.getDouble(_fontScaleKey);
      if (savedScale != null) {
        _fontScale = savedScale.clamp(0.88, 1.22);
      }
      _compactMessages = prefs.getBool(_compactMessagesKey) ?? false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setArabicFontFamily(String family) async {
    final valid = TobiFontCatalog.findArabicFont(family).family;
    if (_arabicFontFamily == valid) return;
    _arabicFontFamily = valid;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_arabicFontKey, valid);
    } catch (_) {}
  }

  Future<void> setEnglishFontFamily(String family) async {
    final valid = TobiFontCatalog.findEnglishFont(family).family;
    if (_englishFontFamily == valid) return;
    _englishFontFamily = valid;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_englishFontKey, valid);
    } catch (_) {}
  }

  Future<void> setLightMode(bool value) async {
    if (_isLightMode == value) return;
    _isLightMode = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_lightModeKey, value);
    } catch (_) {}
  }

  Future<void> setLanguageCode(String code) async {
    final normalized = code == 'en' ? 'en' : 'ar';
    if (_languageCode == normalized) return;
    _languageCode = normalized;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_languageKey, normalized);
    } catch (_) {}
  }

  Future<void> setFontScale(double value) async {
    final clamped = value.clamp(0.88, 1.22);
    if ((_fontScale - clamped).abs() < 0.005) return;
    _fontScale = clamped;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_fontScaleKey, clamped);
    } catch (_) {}
  }

  Future<void> setCompactMessages(bool value) async {
    if (_compactMessages == value) return;
    _compactMessages = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_compactMessagesKey, value);
    } catch (_) {}
  }
}

/// Adaptive surface palette for Dark Mode and Light Mode.
class TobiSurfaceColors {
  const TobiSurfaceColors({
    required this.isLight,
    required this.canvas,
    required this.surface,
    required this.surfaceHigh,
    required this.hairline,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.chipFill,
    required this.accentOnLight,
  });

  final bool isLight;
  final Color canvas;
  final Color surface;
  final Color surfaceHigh;
  final Color hairline;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color chipFill;
  final Color accentOnLight;

  Color resolveAccent(Color base) {
    if (!isLight) return base;
    final hsl = HSLColor.fromColor(base);
    if (hsl.lightness > 0.55) {
      return hsl.withLightness(0.38).withSaturation(0.72).toColor();
    }
    return base;
  }

  static TobiSurfaceColors of(bool isLight) {
    if (isLight) {
      return const TobiSurfaceColors(
        isLight: true,
        canvas: Color(0xFFF3F6FB),
        surface: Color(0xFFFFFFFF),
        surfaceHigh: Color(0xFFE9EFF8),
        hairline: Color(0xFFD0D9E8),
        textPrimary: Color(0xFF101828),
        textSecondary: Color(0xFF344054),
        textMuted: Color(0xFF667085),
        chipFill: Color(0xFFEEF3FA),
        accentOnLight: Color(0xFF1D63DC),
      );
    }
    return const TobiSurfaceColors(
      isLight: false,
      canvas: Color(0xFF131314),
      surface: Color(0xFF1E1F20),
      surfaceHigh: Color(0xFF282A2C),
      hairline: Color(0xFF3C4043),
      textPrimary: Color(0xFFE3E3E3),
      textSecondary: Color(0xFFC4C7C5),
      textMuted: Color(0xFF9AA0A6),
      chipFill: Color(0xFF25282D),
      accentOnLight: Color(0xFFA8C7FA),
    );
  }
}
