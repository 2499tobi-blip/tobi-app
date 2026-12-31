import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import 'app_preferences.dart';

class _SceneColorPreset {
  const _SceneColorPreset({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.daySkyTop,
    required this.daySkyBottom,
    required this.dayDuneBase,
    required this.nightSkyTop,
    required this.nightSkyBottom,
    required this.nightDuneBase,
    required this.pillColor,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final Color daySkyTop;
  final Color daySkyBottom;
  final Color dayDuneBase;
  final Color nightSkyTop;
  final Color nightSkyBottom;
  final Color nightDuneBase;
  final Color pillColor;

  String label(bool en) => en ? nameEn : nameAr;
}

const List<_SceneColorPreset> _kScenePresets = [
  _SceneColorPreset(
    id: 'coral',
    nameEn: 'Coral',
    nameAr: 'مرجاني',
    daySkyTop: Color(0xFF948DA6),
    daySkyBottom: Color(0xFFF3D5C1),
    dayDuneBase: Color(0xFFB55A38),
    nightSkyTop: Color(0xFF1F162A),
    nightSkyBottom: Color(0xFF473344),
    nightDuneBase: Color(0xFF3E1E1D),
    pillColor: Color(0xFFB25B3A),
  ),
  _SceneColorPreset(
    id: 'gold',
    nameEn: 'Gold',
    nameAr: 'ذهبي',
    daySkyTop: Color(0xFF8CA0BA),
    daySkyBottom: Color(0xFFF6E3BA),
    dayDuneBase: Color(0xFFC28C2C),
    nightSkyTop: Color(0xFF161923),
    nightSkyBottom: Color(0xFF3C3326),
    nightDuneBase: Color(0xFF3B2B14),
    pillColor: Color(0xFFB38328),
  ),
  _SceneColorPreset(
    id: 'teal',
    nameEn: 'Teal',
    nameAr: 'فيروزي',
    daySkyTop: Color(0xFF4F7A84),
    daySkyBottom: Color(0xFFD6E6DF),
    dayDuneBase: Color(0xFF1C6F6B),
    nightSkyTop: Color(0xFF0E1D2B),
    nightSkyBottom: Color(0xFF1C3B47),
    nightDuneBase: Color(0xFF123236),
    pillColor: Color(0xFF1E6E6B),
  ),
  _SceneColorPreset(
    id: 'purple',
    nameEn: 'Purple',
    nameAr: 'بنفسجي',
    daySkyTop: Color(0xFF7B6F9E),
    daySkyBottom: Color(0xFFE7D4F1),
    dayDuneBase: Color(0xFF6B438F),
    nightSkyTop: Color(0xFF17132B),
    nightSkyBottom: Color(0xFF322352),
    nightDuneBase: Color(0xFF2B1A42),
    pillColor: Color(0xFF6E4396),
  ),
];

/// Compact liquid-glass Sun / Moon pill toggle suitable for the AppBar.
class LiquidGlassModePill extends StatelessWidget {
  const LiquidGlassModePill({
    super.key,
    required this.isLightMode,
    required this.onChanged,
  });

  final bool isLightMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final borderColor = isLightMode
        ? const Color(0xFF0F172A).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.22);
    final bgColor = isLightMode
        ? Colors.white.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.08);
    final thumbColor = isLightMode
        ? const Color(0xFFF59E0B).withValues(alpha: 0.22)
        : Colors.white.withValues(alpha: 0.18);

    return Tooltip(
      message: AppPreferencesController.instance.isEnglish
          ? (isLightMode ? 'Switch to Dark Mode' : 'Switch to Light Mode')
          : (isLightMode ? 'التبديل إلى الوضع الداكن' : 'التبديل إلى الوضع الفاتح'),
      child: GestureDetector(
        onTap: () => onChanged(!isLightMode),
        child: Container(
          width: 68,
          height: 32,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: bgColor,
            border: Border.all(color: borderColor, width: 1.0),
          ),
          child: Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 340),
                curve: Curves.easeOutBack,
                alignment:
                    isLightMode ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  width: 30,
                  height: 24,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: thumbColor,
                    border: Border.all(
                      color: isLightMode
                          ? const Color(0xFFF59E0B).withValues(alpha: 0.55)
                          : Colors.white.withValues(alpha: 0.35),
                      width: 0.9,
                    ),
                  ),
                ),
              ),
              Row(
                textDirection: TextDirection.ltr,
                children: [
                  Expanded(
                    child: Center(
                      child: Icon(
                        Icons.wb_sunny_outlined,
                        size: 15,
                        color: isLightMode
                            ? const Color(0xFFD97706)
                            : Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Icon(
                        Icons.nightlight_outlined,
                        size: 14,
                        color: !isLightMode
                            ? Colors.white
                            : const Color(0xFF475569).withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive "Liquid Glass Controls" card inspired by the reference video:
/// Desert dunes sky with Sun <-> Crescent Moon eclipse animation,
/// liquid glass Toggle, Dunes Stepper, Angle Slider, and Split Color picker.
class LiquidGlassModeCard extends StatefulWidget {
  const LiquidGlassModeCard({
    super.key,
    required this.prefs,
  });

  final AppPreferencesController prefs;

  @override
  State<LiquidGlassModeCard> createState() => _LiquidGlassModeCardState();
}

class _LiquidGlassModeCardState extends State<LiquidGlassModeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timeCtrl;
  int _dunes = 3;
  double _angle = 26;
  int _presetIndex = 0;
  bool _colorSplitOpen = false;

  @override
  void initState() {
    super.initState();
    _timeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
      value: widget.prefs.isLightMode ? 0.0 : 1.0,
    );
    widget.prefs.addListener(_syncFromPrefs);
  }

  void _syncFromPrefs() {
    final target = widget.prefs.isLightMode ? 0.0 : 1.0;
    if ((_timeCtrl.value - target).abs() > 0.01) {
      _timeCtrl.animateTo(target, curve: Curves.easeInOutCubic);
    }
  }

  @override
  void dispose() {
    widget.prefs.removeListener(_syncFromPrefs);
    _timeCtrl.dispose();
    super.dispose();
  }

  void _setLight(bool light) {
    widget.prefs.setLightMode(light);
    _timeCtrl.animateTo(light ? 0.0 : 1.0, curve: Curves.easeInOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final en = widget.prefs.isEnglish;
    final preset = _kScenePresets[_presetIndex];

    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: SizedBox(
        height: 360,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Animated desert dunes + eclipse sky backdrop
            AnimatedBuilder(
              animation: _timeCtrl,
              builder: (context, _) {
                return CustomPaint(
                  painter: _DunesSkyPainter(
                    nightT: _timeCtrl.value,
                    twinkle: _timeCtrl.value,
                    dunes: _dunes,
                    angleDeg: _angle,
                    preset: preset,
                  ),
                );
              },
            ),
            // Foreground liquid-glass controls
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Title
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          en ? 'Liquid Glass' : 'الزجاج السائل',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            shadows: [
                              Shadow(color: Colors.black26, blurRadius: 8),
                            ],
                          ),
                        ),
                        Text(
                          en ? 'Controls' : 'تبديل الأوضاع والألوان',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            shadows: const [
                              Shadow(color: Colors.black26, blurRadius: 6),
                            ],
                          ),
                        ),
                      ],
                    ),
                    // Toggle time + Stepper dunes
                    Row(
                      children: [
                        Expanded(
                          child: _ControlGroup(
                            label: en ? 'Toggle' : 'الوضع',
                            sublabel: en ? 'time' : 'نهار / ليل',
                            child: _GlassTimeToggle(
                              isLight: widget.prefs.isLightMode,
                              onChanged: _setLight,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ControlGroup(
                            label: en ? 'Stepper' : 'طبقات',
                            sublabel: en ? 'dunes' : 'الكثبان',
                            child: _GlassStepper(
                              value: _dunes,
                              onDecrement: _dunes > 2
                                  ? () => setState(() => _dunes--)
                                  : null,
                              onIncrement: _dunes < 6
                                  ? () => setState(() => _dunes++)
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Slider angle
                    _ControlGroup(
                      label: en ? 'Slider' : 'شريط',
                      sublabel: en ? 'angle' : 'زاوية الضوء',
                      child: _GlassAngleSlider(
                        value: _angle,
                        onChanged: (v) => setState(() => _angle = v),
                      ),
                    ),
                    // Split color
                    _ControlGroup(
                      label: en ? 'Split' : 'ألوان',
                      sublabel: en ? 'color' : 'المشهد',
                      child: _GlassSplitColorPicker(
                        presets: _kScenePresets,
                        selectedIndex: _presetIndex,
                        splitOpen: _colorSplitOpen,
                        isEnglish: en,
                        onToggleSplit: () =>
                            setState(() => _colorSplitOpen = !_colorSplitOpen),
                        onSelect: (idx) => setState(() {
                          _presetIndex = idx;
                          _colorSplitOpen = false;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlGroup extends StatelessWidget {
  const _ControlGroup({
    required this.label,
    required this.sublabel,
    required this.child,
  });

  final String label;
  final String sublabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 5),
          child: RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$label ',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    shadows: [Shadow(color: Colors.black38, blurRadius: 4)],
                  ),
                ),
                TextSpan(
                  text: sublabel,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
                    shadows: const [Shadow(color: Colors.black38, blurRadius: 4)],
                  ),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

Widget _liquidGlassCapsule({
  required Widget child,
  double height = 48,
  EdgeInsetsGeometry padding = const EdgeInsets.symmetric(horizontal: 6),
  Color? tint,
}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: Container(
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: (tint ?? Colors.white).withValues(alpha: tint == null ? 0.14 : 0.48),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.42),
            width: 1.0,
          ),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: tint == null ? 0.24 : 0.28),
              (tint ?? Colors.white).withValues(alpha: tint == null ? 0.06 : 0.46),
            ],
          ),
        ),
        child: child,
      ),
    ),
  );
}

class _GlassTimeToggle extends StatelessWidget {
  const _GlassTimeToggle({
    required this.isLight,
    required this.onChanged,
  });

  final bool isLight;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!isLight),
      child: _liquidGlassCapsule(
        padding: const EdgeInsets.all(4),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutBack,
              alignment: isLight ? Alignment.centerLeft : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                child: Container(
                  height: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: Colors.white.withValues(alpha: 0.22),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.6),
                      width: 1.0,
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Center(
                    child: Icon(
                      Icons.wb_sunny_outlined,
                      size: 20,
                      color: isLight
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Icon(
                      Icons.nightlight_outlined,
                      size: 19,
                      color: !isLight
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassStepper extends StatelessWidget {
  const _GlassStepper({
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    return _liquidGlassCapsule(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: onDecrement,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_rounded, color: Colors.white, size: 19),
          ),
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Text(
                '$value',
                key: ValueKey('dune_$value'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onIncrement,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_rounded, color: Colors.white, size: 19),
          ),
        ],
      ),
    );
  }
}

class _GlassAngleSlider extends StatelessWidget {
  const _GlassAngleSlider({
    required this.value,
    required this.onChanged,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return _liquidGlassCapsule(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final frac = (value / 90.0).clamp(0.0, 1.0);
                void updateFromDx(double dx) {
                  final next = ((dx / w) * 90.0).clamp(0.0, 90.0);
                  onChanged(next);
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => updateFromDx(d.localPosition.dx),
                  onHorizontalDragUpdate: (d) => updateFromDx(d.localPosition.dx),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Tick marks
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(24, (i) {
                          final dist = ((i / 23) - frac).abs();
                          final tall = dist < 0.08 ? 22.0 : (dist < 0.16 ? 16.0 : 11.0);
                          return Container(
                            width: 1.8,
                            height: tall,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(
                                alpha: dist < 0.1 ? 0.95 : 0.45,
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          );
                        }),
                      ),
                      // Magnifying glass pill thumb
                      Positioned(
                        left: (frac * (w - 30)).clamp(0.0, math.max(0.0, w - 30)),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.18),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.75),
                              width: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 34,
            child: Text(
              '${value.round()}°',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassSplitColorPicker extends StatelessWidget {
  const _GlassSplitColorPicker({
    required this.presets,
    required this.selectedIndex,
    required this.splitOpen,
    required this.isEnglish,
    required this.onToggleSplit,
    required this.onSelect,
  });

  final List<_SceneColorPreset> presets;
  final int selectedIndex;
  final bool splitOpen;
  final bool isEnglish;
  final VoidCallback onToggleSplit;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final active = presets[selectedIndex];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(anim),
          child: child,
        ),
      ),
      child: splitOpen
          ? Row(
              key: const ValueKey('split_open'),
              children: [
                for (var i = 0; i < presets.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onSelect(i),
                      child: _liquidGlassCapsule(
                        height: 46,
                        tint: presets[i].pillColor,
                        child: Center(
                          child: i == selectedIndex
                              ? const Icon(Icons.check_rounded,
                                  color: Colors.white, size: 18)
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            )
          : GestureDetector(
              key: ValueKey('split_closed_${active.id}'),
              onTap: onToggleSplit,
              child: _liquidGlassCapsule(
                height: 46,
                tint: active.pillColor,
                child: Center(
                  child: Text(
                    active.label(isEnglish),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      shadows: [Shadow(color: Colors.black26, blurRadius: 4)],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _DunesSkyPainter extends CustomPainter {
  _DunesSkyPainter({
    required this.nightT,
    required this.twinkle,
    required this.dunes,
    required this.angleDeg,
    required this.preset,
  });

  final double nightT;
  final double twinkle;
  final int dunes;
  final double angleDeg;
  final _SceneColorPreset preset;

  @override
  void paint(Canvas canvas, Size size) {
    final top = Color.lerp(preset.daySkyTop, preset.nightSkyTop, nightT)!;
    final bottom = Color.lerp(preset.daySkyBottom, preset.nightSkyBottom, nightT)!;
    final angleRad = (angleDeg / 90.0) * (math.pi / 4);

    // Sky gradient
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment(-math.sin(angleRad) * 0.4, -1),
        end: Alignment(math.sin(angleRad) * 0.4, 1),
        colors: [top, bottom],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, skyPaint);

    // Stars (visible at night)
    if (nightT > 0.15) {
      final starPaint = Paint();
      final rng = math.Random(42);
      for (var i = 0; i < 36; i++) {
        final sx = rng.nextDouble() * size.width;
        final sy = rng.nextDouble() * size.height * 0.5;
        final phase = (i % 5) / 5.0;
        final pulse = 0.5 + 0.5 * math.sin((twinkle + phase) * math.pi * 2);
        starPaint.color =
            Colors.white.withValues(alpha: (nightT - 0.15) * 0.85 * pulse);
        canvas.drawCircle(Offset(sx, sy), rng.nextDouble() * 1.4 + 0.5, starPaint);
      }
    }

    // Sun / Crescent Moon with eclipse sweep
    final orbX = size.width * (0.72 + (angleDeg - 26) / 600);
    final orbY = size.height * (0.28 - nightT * 0.08);
    final orbR = size.width * 0.11;

    // Soft halo
    canvas.drawCircle(
      Offset(orbX, orbY),
      orbR * 1.65,
      Paint()
        ..color = (nightT > 0.5
                ? Colors.white.withValues(alpha: 0.16)
                : const Color(0xFFFFF3C4).withValues(alpha: 0.34))
            .withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
    );

    // Main disc
    final discColor = Color.lerp(
      const Color(0xFFFFF6DC),
      const Color(0xFFF3F4F6),
      nightT,
    )!;
    canvas.saveLayer(
      Rect.fromCircle(center: Offset(orbX, orbY), radius: orbR * 1.4),
      Paint(),
    );
    canvas.drawCircle(Offset(orbX, orbY), orbR, Paint()..color = discColor);
    if (nightT > 0.02) {
      // Cutout shadow disc slides in to create the crescent moon eclipse!
      final cutOffset = orbR * (2.1 - nightT * 1.55);
      canvas.drawCircle(
        Offset(orbX - cutOffset, orbY - orbR * 0.18 * nightT),
        orbR * 0.92,
        Paint()..blendMode = BlendMode.clear,
      );
    }
    canvas.restore();

    // Layered dunes
    final baseColor = Color.lerp(preset.dayDuneBase, preset.nightDuneBase, nightT)!;
    for (var i = 0; i < dunes; i++) {
      final frac = i / math.max(1, dunes - 1);
      final yBase = size.height * (0.34 + frac * 0.38);
      final layerColor = Color.lerp(
        bottom,
        baseColor,
        0.28 + frac * 0.72,
      )!;
      final path = Path()..moveTo(0, size.height);
      path.lineTo(0, yBase);
      final amp = 14.0 + frac * 18.0;
      final freq = 1.6 + i * 0.55;
      final shift = (i * 1.7) + (angleDeg / 45.0);
      for (var x = 0.0; x <= size.width; x += 12) {
        final nx = x / size.width;
        final y = yBase +
            math.sin(nx * math.pi * freq + shift) * amp +
            math.cos(nx * math.pi * 0.9 - shift * 0.6) * (amp * 0.35);
        path.lineTo(x, y);
      }
      path.lineTo(size.width, yBase + math.sin(math.pi * freq + shift) * amp);
      path.lineTo(size.width, size.height);
      path.close();

      canvas.drawPath(path, Paint()..color = layerColor);
    }
  }

  @override
  bool shouldRepaint(covariant _DunesSkyPainter old) =>
      old.nightT != nightT ||
      old.twinkle != twinkle ||
      old.dunes != dunes ||
      old.angleDeg != angleDeg ||
      old.preset.id != preset.id;
}
