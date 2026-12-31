import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

enum TobiBackgroundPattern {
  aura,
  nubianGrid,
  stars,
  waves,
  minimal,
  customImage,
}

class TobiThemePreset {
  const TobiThemePreset({
    required this.id,
    required this.name,
    required this.bgTop,
    required this.bgBottom,
    required this.surface,
    required this.primary,
    required this.accent,
    required this.userBubble,
    required this.aiBubble,
    required this.pattern,
  });

  final String id;
  final String name;
  final Color bgTop;
  final Color bgBottom;
  final Color surface;
  final Color primary;
  final Color accent;
  final Color userBubble;
  final Color aiBubble;
  final TobiBackgroundPattern pattern;
}

const List<TobiThemePreset> builtInThemePresets = [
  TobiThemePreset(
    id: 'gemini_dark',
    name: 'جيمناي الداكن (افتراضي)',
    bgTop: Color(0xFF131314),
    bgBottom: Color(0xFF131314),
    surface: Color(0xFF1E1F20),
    primary: Color(0xFFA8C7FA),
    accent: Color(0xFFA8C7FA),
    userBubble: Color(0xFF282A2C),
    aiBubble: Color(0xFF1E1F20),
    pattern: TobiBackgroundPattern.minimal,
  ),
  TobiThemePreset(
    id: 'deep_nile',
    name: 'النيل العميق',
    bgTop: Color(0xFF0A1120),
    bgBottom: Color(0xFF060A12),
    surface: Color(0xFF111B2E),
    primary: Color(0xFF6C8CFF),
    accent: Color(0xFFF5B841),
    userBubble: Color(0xFF19243E),
    aiBubble: Color(0xFF111B2E),
    pattern: TobiBackgroundPattern.nubianGrid,
  ),
  TobiThemePreset(
    id: 'nubian_gold',
    name: 'الذهب النوبي',
    bgTop: Color(0xFF1C1408),
    bgBottom: Color(0xFF0A0805),
    surface: Color(0xFF231B0E),
    primary: Color(0xFFF59E0B),
    accent: Color(0xFFFDE047),
    userBubble: Color(0xFF332611),
    aiBubble: Color(0xFF1F170B),
    pattern: TobiBackgroundPattern.nubianGrid,
  ),
  TobiThemePreset(
    id: 'omdurman_sunset',
    name: 'غروب أم درمان',
    bgTop: Color(0xFF261224),
    bgBottom: Color(0xFF0F0812),
    surface: Color(0xFF2C172C),
    primary: Color(0xFFFB7185),
    accent: Color(0xFFFBBF24),
    userBubble: Color(0xFF3D1E38),
    aiBubble: Color(0xFF221124),
    pattern: TobiBackgroundPattern.waves,
  ),
  TobiThemePreset(
    id: 'meroe_emerald',
    name: 'زمرد مروي',
    bgTop: Color(0xFF071F19),
    bgBottom: Color(0xFF040D0B),
    surface: Color(0xFF0D2B24),
    primary: Color(0xFF2DD4BF),
    accent: Color(0xFF4ADE80),
    userBubble: Color(0xFF133A31),
    aiBubble: Color(0xFF0B241E),
    pattern: TobiBackgroundPattern.aura,
  ),
  TobiThemePreset(
    id: 'cyber_space',
    name: 'الفضاء السايبيري',
    bgTop: Color(0xFF080A1F),
    bgBottom: Color(0xFF03040B),
    surface: Color(0xFF12163A),
    primary: Color(0xFF22D3EE),
    accent: Color(0xFFE879F9),
    userBubble: Color(0xFF1C2052),
    aiBubble: Color(0xFF10132E),
    pattern: TobiBackgroundPattern.stars,
  ),
  TobiThemePreset(
    id: 'royal_amethyst',
    name: 'البنفسجي الملكي',
    bgTop: Color(0xFF170E2E),
    bgBottom: Color(0xFF080512),
    surface: Color(0xFF201540),
    primary: Color(0xFFA78BFA),
    accent: Color(0xFFF472B6),
    userBubble: Color(0xFF2C1D56),
    aiBubble: Color(0xFF191033),
    pattern: TobiBackgroundPattern.stars,
  ),
  TobiThemePreset(
    id: 'karkadeh_crimson',
    name: 'أحمر الكركدي',
    bgTop: Color(0xFF290B14),
    bgBottom: Color(0xFF100408),
    surface: Color(0xFF33111B),
    primary: Color(0xFFF43F5E),
    accent: Color(0xFFFDA4AF),
    userBubble: Color(0xFF441624),
    aiBubble: Color(0xFF260C14),
    pattern: TobiBackgroundPattern.aura,
  ),
  TobiThemePreset(
    id: 'sudan_coffee',
    name: 'دفء القهوة العربية',
    bgTop: Color(0xFF1D130D),
    bgBottom: Color(0xFF0C0704),
    surface: Color(0xFF291C14),
    primary: Color(0xFFD97706),
    accent: Color(0xFFFCD34D),
    userBubble: Color(0xFF38261B),
    aiBubble: Color(0xFF21160F),
    pattern: TobiBackgroundPattern.minimal,
  ),
  TobiThemePreset(
    id: 'ocean_breeze',
    name: 'البحر الأحمر',
    bgTop: Color(0xFF071A2C),
    bgBottom: Color(0xFF030B14),
    surface: Color(0xFF0E2942),
    primary: Color(0xFF38BDF8),
    accent: Color(0xFF67E8F9),
    userBubble: Color(0xFF133657),
    aiBubble: Color(0xFF0B2136),
    pattern: TobiBackgroundPattern.waves,
  ),
  TobiThemePreset(
    id: 'oled_midnight',
    name: 'أسود OLED موفر للطاقة',
    bgTop: Color(0xFF000000),
    bgBottom: Color(0xFF000000),
    surface: Color(0xFF0C0F17),
    primary: Color(0xFF60A5FA),
    accent: Color(0xFFF5B841),
    userBubble: Color(0xFF141B29),
    aiBubble: Color(0xFF0C101A),
    pattern: TobiBackgroundPattern.minimal,
  ),
];

const List<Color> themeSwatchColors = [
  Color(0xFF070B14),
  Color(0xFF0A1120),
  Color(0xFF141D35),
  Color(0xFF1F2937),
  Color(0xFF0F2922),
  Color(0xFF261224),
  Color(0xFF1C1408),
  Color(0xFF000000),
  Color(0xFF6C8CFF),
  Color(0xFF38BDF8),
  Color(0xFF2DD4BF),
  Color(0xFF4ADE80),
  Color(0xFFF5B841),
  Color(0xFFFB7185),
  Color(0xFFA78BFA),
  Color(0xFFE879F9),
  Color(0xFFF97316),
  Color(0xFFF43F5E),
  Color(0xFFFFFFFF),
  Color(0xFFCBD5E1),
];

class TobiThemeConfig {
  const TobiThemeConfig({
    this.presetId = 'gemini_dark',
    this.bgTop = const Color(0xFF131314),
    this.bgBottom = const Color(0xFF131314),
    this.surface = const Color(0xFF1E1F20),
    this.primary = const Color(0xFFA8C7FA),
    this.accent = const Color(0xFFA8C7FA),
    this.userBubble = const Color(0xFF282A2C),
    this.aiBubble = const Color(0xFF1E1F20),
    this.pattern = TobiBackgroundPattern.minimal,
    this.bubbleRadius = 20.0,
    this.animationSpeed = 1.0,
    this.backgroundImageBase64,
    this.backgroundOpacity = 0.28,
    this.showFloatingOrb = true,
    this.wakeWordEnabled = false,
  });

  final String presetId;
  final Color bgTop;
  final Color bgBottom;
  final Color surface;
  final Color primary;
  final Color accent;
  final Color userBubble;
  final Color aiBubble;
  final TobiBackgroundPattern pattern;
  final double bubbleRadius;
  final double animationSpeed;
  final String? backgroundImageBase64;
  final double backgroundOpacity;
  final bool showFloatingOrb;
  final bool wakeWordEnabled;

  TobiThemeConfig copyWith({
    String? presetId,
    Color? bgTop,
    Color? bgBottom,
    Color? surface,
    Color? primary,
    Color? accent,
    Color? userBubble,
    Color? aiBubble,
    TobiBackgroundPattern? pattern,
    double? bubbleRadius,
    double? animationSpeed,
    String? backgroundImageBase64,
    bool clearBackgroundImage = false,
    double? backgroundOpacity,
    bool? showFloatingOrb,
    bool? wakeWordEnabled,
  }) {
    return TobiThemeConfig(
      presetId: presetId ?? this.presetId,
      bgTop: bgTop ?? this.bgTop,
      bgBottom: bgBottom ?? this.bgBottom,
      surface: surface ?? this.surface,
      primary: primary ?? this.primary,
      accent: accent ?? this.accent,
      userBubble: userBubble ?? this.userBubble,
      aiBubble: aiBubble ?? this.aiBubble,
      pattern: pattern ?? this.pattern,
      bubbleRadius: bubbleRadius ?? this.bubbleRadius,
      animationSpeed: animationSpeed ?? this.animationSpeed,
      backgroundImageBase64: clearBackgroundImage
          ? null
          : (backgroundImageBase64 ?? this.backgroundImageBase64),
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      showFloatingOrb: showFloatingOrb ?? this.showFloatingOrb,
      wakeWordEnabled: wakeWordEnabled ?? this.wakeWordEnabled,
    );
  }

  TobiThemeConfig applyPreset(TobiThemePreset p) => copyWith(
        presetId: p.id,
        bgTop: p.bgTop,
        bgBottom: p.bgBottom,
        surface: p.surface,
        primary: p.primary,
        accent: p.accent,
        userBubble: p.userBubble,
        aiBubble: p.aiBubble,
        pattern: p.pattern,
      );

  Map<String, dynamic> toJson() => {
        'presetId': presetId,
        'bgTop': bgTop.toARGB32(),
        'bgBottom': bgBottom.toARGB32(),
        'surface': surface.toARGB32(),
        'primary': primary.toARGB32(),
        'accent': accent.toARGB32(),
        'userBubble': userBubble.toARGB32(),
        'aiBubble': aiBubble.toARGB32(),
        'pattern': pattern.name,
        'bubbleRadius': bubbleRadius,
        'animationSpeed': animationSpeed,
        'backgroundImageBase64': backgroundImageBase64,
        'backgroundOpacity': backgroundOpacity,
        'showFloatingOrb': showFloatingOrb,
        'wakeWordEnabled': wakeWordEnabled,
      };

  factory TobiThemeConfig.fromJson(Map<String, dynamic> json) {
    Color col(String k, Color fallback) =>
        json[k] is int ? Color(json[k] as int) : fallback;
    final patName = json['pattern'] as String?;
    final pat = TobiBackgroundPattern.values.firstWhere(
      (e) => e.name == patName,
      orElse: () => TobiBackgroundPattern.minimal,
    );
    return TobiThemeConfig(
      presetId: json['presetId'] as String? ?? 'gemini_dark',
      bgTop: col('bgTop', const Color(0xFF131314)),
      bgBottom: col('bgBottom', const Color(0xFF131314)),
      surface: col('surface', const Color(0xFF1E1F20)),
      primary: col('primary', const Color(0xFFA8C7FA)),
      accent: col('accent', const Color(0xFFA8C7FA)),
      userBubble: col('userBubble', const Color(0xFF282A2C)),
      aiBubble: col('aiBubble', const Color(0xFF1E1F20)),
      pattern: pat,
      bubbleRadius: (json['bubbleRadius'] as num?)?.toDouble() ?? 20.0,
      animationSpeed: (json['animationSpeed'] as num?)?.toDouble() ?? 1.0,
      backgroundImageBase64: json['backgroundImageBase64'] as String?,
      backgroundOpacity: (json['backgroundOpacity'] as num?)?.toDouble() ?? 0.28,
      showFloatingOrb: json['showFloatingOrb'] as bool? ?? true,
      wakeWordEnabled: json['wakeWordEnabled'] as bool? ?? false,
    );
  }
}

class ThemePreferencesStore {
  static const _prefsKey = 'tobi.theme.config.v2';

  Future<TobiThemeConfig> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return const TobiThemeConfig();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return TobiThemeConfig.fromJson(decoded);
      }
    } catch (_) {}
    return const TobiThemeConfig();
  }

  Future<void> save(TobiThemeConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(config.toJson()));
    } catch (_) {}
  }
}

class TobiThemedBackdrop extends StatelessWidget {
  const TobiThemedBackdrop({
    super.key,
    required this.theme,
    required this.child,
  });

  final TobiThemeConfig theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Uint8List? bgBytes;
    if (theme.backgroundImageBase64 != null &&
        theme.backgroundImageBase64!.isNotEmpty) {
      try {
        bgBytes = base64Decode(theme.backgroundImageBase64!);
      } catch (_) {}
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [theme.bgTop, theme.bgBottom],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (bgBytes != null)
            Opacity(
              opacity: theme.backgroundOpacity.clamp(0.05, 0.9),
              child: Image.memory(
                bgBytes,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          if (theme.pattern != TobiBackgroundPattern.minimal)
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _BackdropPatternPainter(
                    pattern: theme.pattern,
                    primary: theme.primary,
                    accent: theme.accent,
                  ),
                ),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

class _BackdropPatternPainter extends CustomPainter {
  const _BackdropPatternPainter({
    required this.pattern,
    required this.primary,
    required this.accent,
  });

  final TobiBackgroundPattern pattern;
  final Color primary;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (pattern == TobiBackgroundPattern.aura) {
      final paint = Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.5, -0.3),
          radius: 0.9,
          colors: [primary.withValues(alpha: 0.14), Colors.transparent],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, paint);
    } else if (pattern == TobiBackgroundPattern.nubianGrid) {
      final line = Paint()
        ..color = accent.withValues(alpha: 0.055)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 64) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
      }
      for (var y = 0.0; y < size.height; y += 64) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      }
    } else if (pattern == TobiBackgroundPattern.stars) {
      final dot = Paint()..color = accent.withValues(alpha: 0.25);
      final rnd = math.Random(42);
      for (var i = 0; i < 42; i++) {
        canvas.drawCircle(
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
          rnd.nextDouble() * 2.1 + 0.6,
          dot,
        );
      }
    } else if (pattern == TobiBackgroundPattern.waves) {
      final wave = Paint()
        ..color = primary.withValues(alpha: 0.09)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      for (var band = 0; band < 4; band++) {
        final path = Path();
        final yBase = size.height * (0.2 + band * 0.2);
        path.moveTo(0, yBase);
        for (var x = 0.0; x <= size.width; x += 24) {
          path.lineTo(x, yBase + math.sin(x * 0.014 + band) * 20);
        }
        canvas.drawPath(path, wave);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPatternPainter oldDelegate) =>
      oldDelegate.pattern != pattern ||
      oldDelegate.primary != primary ||
      oldDelegate.accent != accent;
}

class ThemeCustomizationSheet extends StatefulWidget {
  const ThemeCustomizationSheet({
    super.key,
    required this.initialTheme,
    required this.onChanged,
  });

  final TobiThemeConfig initialTheme;
  final ValueChanged<TobiThemeConfig> onChanged;

  @override
  State<ThemeCustomizationSheet> createState() =>
      _ThemeCustomizationSheetState();
}

class _ThemeCustomizationSheetState extends State<ThemeCustomizationSheet> {
  late TobiThemeConfig _theme;

  @override
  void initState() {
    super.initState();
    _theme = widget.initialTheme;
  }

  void _update(TobiThemeConfig next) {
    setState(() => _theme = next);
    widget.onChanged(next);
  }

  Future<void> _pickCustomBgImage() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.length > 4 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppPreferencesController.instance.isEnglish
                    ? 'Please choose an image smaller than 4 MB for the background.'
                    : 'اختار صورة أقل من 4 ميجابايت للخلفية.',
              ),
            ),
          );
        }
        return;
      }
      _update(_theme.copyWith(
        backgroundImageBase64: base64Encode(bytes),
        pattern: TobiBackgroundPattern.customImage,
      ));
    } catch (_) {}
  }

  String _localizedPresetName(TobiThemePreset preset, bool en) {
    if (!en) return preset.name;
    return switch (preset.id) {
      'gemini_dark' => 'Gemini Dark (Default)',
      'deep_nile' => 'Deep Nile',
      'nubian_gold' => 'Nubian Gold',
      'omdurman_sunset' => 'Omdurman Sunset',
      'meroe_emerald' => 'Meroe Emerald',
      'cyber_space' => 'Cyber Space',
      'royal_violet' => 'Royal Violet',
      'hibiscus_red' => 'Hibiscus Red',
      'arabic_coffee' => 'Arabic Coffee',
      'red_sea' => 'Red Sea',
      'oled_black' => 'OLED Black Saver',
      _ => preset.name,
    };
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final prefs = AppPreferencesController.instance;
        final en = prefs.isEnglish;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final accent = palette.resolveAccent(_theme.accent);

        return Directionality(
          textDirection: en ? TextDirection.ltr : TextDirection.rtl,
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.84,
            maxChildSize: 0.95,
            builder: (context, scroll) => Material(
              color: palette.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
              clipBehavior: Clip.antiAlias,
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: palette.textMuted.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                        colors: [
                          accent.withValues(alpha: palette.isLight ? 0.14 : 0.22),
                          palette.surfaceHigh,
                        ],
                      ),
                      border: Border.all(color: palette.hairline),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            gradient: LinearGradient(
                              colors: [accent, _theme.primary],
                            ),
                          ),
                          child: const Icon(Icons.palette_rounded,
                              color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                en
                                    ? 'Customize Themes, Backgrounds & Colors'
                                    : 'تخصيص السمات والخلفيات والألوان',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                en
                                    ? 'Pick a preset card or craft your own palette'
                                    : 'اختر سمة جاهزة أو صمّم ألوانك بنفسك',
                                style: TextStyle(
                                  color: palette.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    en ? 'Built-in Themes:' : 'سمات جاهزة:',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 520 ? 3 : 2;
                      final w = (constraints.maxWidth - (cols - 1) * 10) / cols;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final preset in builtInThemePresets)
                            SizedBox(
                              width: w,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () =>
                                    _update(_theme.applyPreset(preset)),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    color: palette.surfaceHigh,
                                    border: Border.all(
                                      color: _theme.presetId == preset.id
                                          ? preset.accent
                                          : palette.hairline,
                                      width: _theme.presetId == preset.id
                                          ? 2.0
                                          : 1.0,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        height: 44,
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(11),
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              preset.bgTop,
                                              preset.bgBottom,
                                            ],
                                          ),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.14),
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  width: 10,
                                                  height: 10,
                                                  decoration: BoxDecoration(
                                                    color: preset.accent,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Container(
                                                  height: 6,
                                                  width: 28,
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.3),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            99),
                                                  ),
                                                ),
                                                const Spacer(),
                                                if (_theme.presetId ==
                                                    preset.id)
                                                  Icon(
                                                    Icons.check_circle_rounded,
                                                    size: 14,
                                                    color: preset.accent,
                                                  ),
                                              ],
                                            ),
                                            Align(
                                              alignment:
                                                  AlignmentDirectional.centerEnd,
                                              child: Container(
                                                height: 8,
                                                width: 42,
                                                decoration: BoxDecoration(
                                                  color: preset.accent
                                                      .withValues(alpha: 0.85),
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      Text(
                                        _localizedPresetName(preset, en),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.8,
                                          fontWeight: FontWeight.w700,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  Text(
                    en ? 'Accent & Button Color:' : 'لون التمييز والأزرار:',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  _SwatchRow(
                    selected: _theme.accent,
                    onPick: (c) =>
                        _update(_theme.copyWith(accent: c, presetId: 'custom')),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    en ? 'Primary Color:' : 'اللون الأساسي والتمييز:',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  _SwatchRow(
                    selected: _theme.primary,
                    onPick: (c) => _update(
                        _theme.copyWith(primary: c, presetId: 'custom')),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    en ? 'Top Background Color:' : 'لون الخلفية العلوي:',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  _SwatchRow(
                    selected: _theme.bgTop,
                    onPick: (c) =>
                        _update(_theme.copyWith(bgTop: c, presetId: 'custom')),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    en ? 'Your Message Bubble Color:' : 'لون فقاعات رسائلك:',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  _SwatchRow(
                    selected: _theme.userBubble,
                    onPick: (c) => _update(
                        _theme.copyWith(userBubble: c, presetId: 'custom')),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    en ? 'Background Pattern & Image:' : 'نمط الخلفية وصورتها:',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final pat in en
                          ? const [
                              (TobiBackgroundPattern.nubianGrid, 'Nubian Grid'),
                              (TobiBackgroundPattern.aura, 'Soft Aura'),
                              (TobiBackgroundPattern.stars, 'Night Stars'),
                              (TobiBackgroundPattern.waves, 'Nile Waves'),
                              (TobiBackgroundPattern.minimal, 'Minimal'),
                            ]
                          : const [
                              (TobiBackgroundPattern.nubianGrid, 'شبكة نوبية'),
                              (TobiBackgroundPattern.aura, 'هالة ناعمة'),
                              (TobiBackgroundPattern.stars, 'نجوم الليل'),
                              (TobiBackgroundPattern.waves, 'أمواج النيل'),
                              (TobiBackgroundPattern.minimal, 'هادئ'),
                            ])
                        ChoiceChip(
                          label: Text(pat.$2),
                          selected: _theme.pattern == pat.$1,
                          onSelected: (_) =>
                              _update(_theme.copyWith(pattern: pat.$1)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _pickCustomBgImage,
                        icon: const Icon(Icons.wallpaper_rounded),
                        label: Text(en
                            ? 'Upload custom background'
                            : 'رفع صورة خلفية خاصة'),
                      ),
                      if (_theme.backgroundImageBase64 != null)
                        TextButton.icon(
                          onPressed: () => _update(_theme.copyWith(
                            clearBackgroundImage: true,
                            pattern: TobiBackgroundPattern.nubianGrid,
                          )),
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: Text(en ? 'Remove image' : 'حذف الصورة'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    en
                        ? 'Bubble radius (${_theme.bubbleRadius.round()}px)'
                        : 'حواف الفقاعات (${_theme.bubbleRadius.round()}px)',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                  Slider(
                    value: _theme.bubbleRadius.clamp(10, 30),
                    min: 10,
                    max: 30,
                    onChanged: (v) =>
                        _update(_theme.copyWith(bubbleRadius: v)),
                  ),
                  Text(
                    en
                        ? 'Animation speed (${_theme.animationSpeed.toStringAsFixed(1)}x)'
                        : 'سرعة حركة الشخصية (${_theme.animationSpeed.toStringAsFixed(1)}x)',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                  Slider(
                    value: _theme.animationSpeed.clamp(0.6, 1.6),
                    min: 0.6,
                    max: 1.6,
                    onChanged: (v) =>
                        _update(_theme.copyWith(animationSpeed: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      en
                          ? 'Floating Tobi Orb (Live Chat)'
                          : 'دائرة توبي العائمة (Live Chat Orb)',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      en
                          ? 'Floating logo orb for live chat & screen sharing'
                          : 'دائرة شعار توبي للمحادثة الحية ومشاركة الشاشة',
                      style: TextStyle(color: palette.textMuted, fontSize: 12),
                    ),
                    value: _theme.showFloatingOrb,
                    onChanged: (v) =>
                        _update(_theme.copyWith(showFloatingOrb: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      en
                          ? 'Wake Word Listening (Hey Tobi)'
                          : 'الاستماع لكلمة التنبيه (Hey Tobi / يا توبي / Wake up Bixby)',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      en
                          ? 'Tobi responds immediately when called by voice'
                          : 'يستجيب توبي فوراً عند مناداته بالصوت',
                      style: TextStyle(color: palette.textMuted, fontSize: 12),
                    ),
                    value: _theme.wakeWordEnabled,
                    onChanged: (v) =>
                        _update(_theme.copyWith(wakeWordEnabled: v)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SwatchRow extends StatelessWidget {
  const _SwatchRow({required this.selected, required this.onPick});

  final Color selected;
  final ValueChanged<Color> onPick;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in themeSwatchColors)
          InkWell(
            onTap: () => onPick(c),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected.toARGB32() == c.toARGB32()
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.25),
                  width: selected.toARGB32() == c.toARGB32() ? 2.8 : 1.2,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
