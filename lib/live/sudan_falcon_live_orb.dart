import 'dart:math' as math;

import 'package:flutter/material.dart';

enum SudanLiveOrbState {
  idle,
  listening,
  thinking,
  speaking,
}

/// Gemini Live-inspired glowing orbital sphere featuring a gently waving
/// Sudanese flag backdrop and a sculpted golden-white falcon / secretarybird
/// (`صقر الجديان`) that reacts smoothly to live microphone audio levels.
class SudanFalconLiveOrb extends StatefulWidget {
  const SudanFalconLiveOrb({
    super.key,
    required this.state,
    this.micLevel = 0.0,
    this.size = 184,
    this.allowContinuousIdleLoop = true,
    this.onTap,
  });

  final SudanLiveOrbState state;
  final double micLevel;
  final double size;
  final bool allowContinuousIdleLoop;
  final VoidCallback? onTap;

  @override
  State<SudanFalconLiveOrb> createState() => _SudanFalconLiveOrbState();
}

class _SudanFalconLiveOrbState extends State<SudanFalconLiveOrb>
    with TickerProviderStateMixin {
  late final AnimationController _ambientCtrl;
  late final AnimationController _waveCtrl;

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant SudanFalconLiveOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state ||
        oldWidget.allowContinuousIdleLoop != widget.allowContinuousIdleLoop) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    // Repeat continuously during active listening/thinking; play a smooth finite
    // animated wave burst when entering or switching states so widgets stay fluid
    // while widget tests (pumpAndSettle) never stall on endless idle tickers.
    if (widget.state == SudanLiveOrbState.listening) {
      if (!_ambientCtrl.isAnimating) _ambientCtrl.repeat();
      if (!_waveCtrl.isAnimating) _waveCtrl.repeat();
    } else if (widget.allowContinuousIdleLoop) {
      _ambientCtrl
        ..stop()
        ..forward(from: 0.0);
      _waveCtrl
        ..stop()
        ..forward(from: 0.0);
    } else {
      _ambientCtrl.stop();
      _waveCtrl.stop();
    }
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    _waveCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dim = widget.size;
    final clampedLevel = widget.micLevel.clamp(0.0, 1.0);
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: Listenable.merge([_ambientCtrl, _waveCtrl]),
        builder: (context, _) {
          final orbit = _ambientCtrl.value;
          final wave = _waveCtrl.value;
          final active = widget.state != SudanLiveOrbState.idle;
          final breath = math.sin(wave * math.pi * 2) * 0.5 + 0.5;
          final reactiveScale = widget.state == SudanLiveOrbState.listening
              ? 1.0 + (clampedLevel * 0.09) + (breath * 0.02)
              : active
                  ? 1.0 + breath * 0.04
                  : 1.0 + breath * 0.015;

          return SizedBox(
            width: dim,
            height: dim,
            child: Transform.scale(
              scale: reactiveScale,
              child: CustomPaint(
                size: Size.square(dim),
                painter: _SudanFalconOrbPainter(
                  orbitProgress: orbit,
                  waveProgress: wave,
                  state: widget.state,
                  micLevel: clampedLevel,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SudanFalconOrbPainter extends CustomPainter {
  const _SudanFalconOrbPainter({
    required this.orbitProgress,
    required this.waveProgress,
    required this.state,
    required this.micLevel,
  });

  final double orbitProgress;
  final double waveProgress;
  final SudanLiveOrbState state;
  final double micLevel;

  static const _sudanRed = Color(0xFFD21034);
  static const _sudanWhite = Color(0xFFF8FAFC);
  static const _sudanBlack = Color(0xFF0F172A);
  static const _sudanGreen = Color(0xFF007A33);
  static const _falconGold = Color(0xFFFDE68A);
  static const _liveCyan = Color(0xFF38BDF8);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width * 0.48;
    final orbR = size.width * 0.345;
    final breath = 0.5 + 0.5 * math.sin(waveProgress * math.pi * 2);

    final primaryGlow = switch (state) {
      SudanLiveOrbState.listening => const Color(0xFF10B981),
      SudanLiveOrbState.thinking => const Color(0xFFF59E0B),
      SudanLiveOrbState.speaking => _liveCyan,
      SudanLiveOrbState.idle => _liveCyan,
    };

    // 1. Atmospheric Gemini Live multi-color halo glow
    final glowRadius = orbR * (1.42 + micLevel * 0.24 + breath * 0.06);
    canvas.drawCircle(
      center,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            primaryGlow.withValues(alpha: 0.36 + micLevel * 0.25),
            _sudanGreen.withValues(alpha: 0.16),
            _sudanRed.withValues(alpha: 0.10),
            Colors.transparent,
          ],
          stops: const [0.32, 0.58, 0.78, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
    );

    // 2. Counter-rotating orbital gradient rings (Gemini Live signature feel)
    final spinMultiplier = state == SudanLiveOrbState.thinking ? 2.0 : 1.0;
    final ringPaintOuter = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        transform: GradientRotation(orbitProgress * math.pi * 2 * spinMultiplier),
        colors: [
          _sudanGreen.withValues(alpha: 0.0),
          _sudanGreen.withValues(alpha: 0.90),
          _sudanWhite.withValues(alpha: 0.85),
          _sudanRed.withValues(alpha: 0.85),
          _liveCyan.withValues(alpha: 0.75),
          _sudanGreen.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: outerR * 0.87));
    canvas.drawCircle(center, outerR * 0.87, ringPaintOuter);

    final ringPaintInner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = SweepGradient(
        transform: GradientRotation(-orbitProgress * math.pi * 2.5 * spinMultiplier),
        colors: [
          Colors.transparent,
          primaryGlow.withValues(alpha: 0.85),
          _falconGold.withValues(alpha: 0.7),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: outerR * 0.79));
    canvas.drawCircle(center, outerR * 0.79, ringPaintInner);

    // 3. Audio-reactive radial equalizer rays around perimeter
    const barCount = 28;
    for (var i = 0; i < barCount; i++) {
      final angle = (i / barCount) * math.pi * 2 + orbitProgress * math.pi * 0.5;
      final harmonic =
          0.5 + 0.5 * math.sin(waveProgress * math.pi * 4 + i * 0.9);
      final amp = state == SudanLiveOrbState.listening
          ? (0.15 + micLevel * 0.95 * harmonic)
          : state == SudanLiveOrbState.idle
              ? (0.06 + 0.08 * harmonic)
              : (0.22 + 0.35 * harmonic);
      final r0 = orbR + 6;
      final r1 = r0 + (outerR - orbR - 8) * amp.clamp(0.05, 1.0);
      final p0 = Offset(
        center.dx + math.cos(angle) * r0,
        center.dy + math.sin(angle) * r0,
      );
      final p1 = Offset(
        center.dx + math.cos(angle) * r1,
        center.dy + math.sin(angle) * r1,
      );
      final rayColor = i % 3 == 0
          ? _sudanGreen
          : i % 3 == 1
              ? _sudanRed
              : _liveCyan;
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = rayColor.withValues(alpha: 0.45 + 0.45 * amp.clamp(0.0, 1.0))
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }

    // 4. Glass Sphere Base + Waving Sudan Flag clipped cleanly inside
    final orbRect = Rect.fromCircle(center: center, radius: orbR);
    final orbClip = Path()..addOval(orbRect);

    canvas.save();
    canvas.clipPath(orbClip);

    // Dark spherical glass background
    canvas.drawCircle(
      center,
      orbR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.25, -0.3),
          colors: const [Color(0xFF1A2942), Color(0xFF0A101D)],
        ).createShader(orbRect),
    );

    // Stylized gently waving Sudanese flag across the center of the orb
    _paintWavingSudanFlag(canvas, center, orbR, waveProgress);

    // Inner circular vignette for 3D Gemini sphere depth
    canvas.drawCircle(
      center,
      orbR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            Colors.transparent,
            const Color(0xFF050A14).withValues(alpha: 0.58),
          ],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(orbRect),
    );

    // 5. Sudanese Falcon / Secretarybird (صقر الجديان) soaring in crisp metallic white-gold
    _paintSudanFalcon(canvas, center, orbR, waveProgress, breath, state, micLevel);

    // Top-left glossy glass reflection highlight
    final specRect = Rect.fromCenter(
      center: Offset(center.dx - orbR * 0.28, center.dy - orbR * 0.36),
      width: orbR * 0.95,
      height: orbR * 0.48,
    );
    canvas.drawOval(
      specRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(specRect),
    );

    canvas.restore();

    // Crisp luminous orb rim border
    canvas.drawCircle(
      center,
      orbR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.65),
            primaryGlow.withValues(alpha: 0.75),
            _sudanGreen.withValues(alpha: 0.65),
          ],
        ).createShader(orbRect),
    );
  }

  void _paintWavingSudanFlag(
    Canvas canvas,
    Offset center,
    double orbR,
    double waveProgress,
  ) {
    final left = center.dx - orbR * 1.05;
    final right = center.dx + orbR * 1.05;
    final totalW = right - left;
    final topY = center.dy - orbR * 0.68;
    final flagH = orbR * 1.36;
    final bandH = flagH / 3.0;
    const steps = 20;

    double waveDy(double tFrac) =>
        math.sin(waveProgress * math.pi * 2 + tFrac * math.pi * 2.1) *
        (orbR * 0.065) *
        (0.35 + 0.65 * tFrac);

    void drawWaveBand(int index, Color color) {
      final y0Base = topY + index * bandH;
      final y1Base = y0Base + bandH + 0.8;
      final p = Path();
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final x = left + totalW * t;
        final y = y0Base + waveDy(t);
        if (i == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      for (var i = steps; i >= 0; i--) {
        final t = i / steps;
        final x = left + totalW * t;
        final y = y1Base + waveDy(t);
        p.lineTo(x, y);
      }
      p.close();
      canvas.drawPath(p, Paint()..color = color.withValues(alpha: 0.90));
    }

    drawWaveBand(0, _sudanRed);
    drawWaveBand(1, _sudanWhite);
    drawWaveBand(2, _sudanBlack);

    // Subtle fabric fold shading highlight along wave crest
    final sheen = Path();
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = left + totalW * t;
      final y = topY + waveDy(t);
      if (i == 0) {
        sheen.moveTo(x, y);
      } else {
        sheen.lineTo(x, y);
      }
    }
    for (var i = steps; i >= 0; i--) {
      final t = i / steps;
      final x = left + totalW * t;
      final y = topY + flagH + waveDy(t);
      sheen.lineTo(x, y);
    }
    sheen.close();
    canvas.drawPath(
      sheen,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 0.08),
            Colors.white.withValues(alpha: 0.14),
            Colors.black.withValues(alpha: 0.16),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromLTWH(left, topY, totalW, flagH)),
    );

    // Sudanese Emerald Green hoist triangle on the left
    final triTipX = left + totalW * 0.44;
    final triTipY = center.dy + waveDy(0.44);
    final greenTri = Path()
      ..moveTo(left, topY + waveDy(0.0) - 2)
      ..lineTo(triTipX, triTipY)
      ..lineTo(left, topY + flagH + waveDy(0.0) + 2)
      ..close();
    canvas.drawPath(greenTri, Paint()..color = _sudanGreen.withValues(alpha: 0.96));
  }

  void _paintSudanFalcon(
    Canvas canvas,
    Offset center,
    double orbR,
    double waveProgress,
    double breath,
    SudanLiveOrbState state,
    double micLevel,
  ) {
    final s = orbR * 0.72;
    final flapSpeed = state == SudanLiveOrbState.idle ? 1.0 : 2.0;
    final flapAngle =
        math.sin(waveProgress * math.pi * 2 * flapSpeed) *
        (0.055 + micLevel * 0.08 + (state != SudanLiveOrbState.idle ? 0.03 : 0.0));
    final bobY = math.sin(waveProgress * math.pi * 2) * (s * 0.03);

    canvas.save();
    canvas.translate(center.dx + s * 0.04, center.dy + s * 0.06 + bobY);

    // Build unified soaring Sudanese Secretarybird / Falcon path
    // Wings are transformed subtly for living flight animation
    Path buildWing(double dir) {
      return Path()
        ..moveTo(0, -s * 0.12)
        ..cubicTo(
          dir * s * 0.25,
          -s * 0.52,
          dir * s * 0.72,
          -s * 0.72,
          dir * s * 1.02,
          -s * 0.44,
        )
        // Wingtip primary feathers step-in
        ..lineTo(dir * s * 0.86, -s * 0.30)
        ..lineTo(dir * s * 0.95, -s * 0.22)
        ..lineTo(dir * s * 0.76, -s * 0.14)
        ..lineTo(dir * s * 0.84, -s * 0.05)
        ..lineTo(dir * s * 0.60, s * 0.02)
        ..quadraticBezierTo(dir * s * 0.28, s * 0.06, dir * s * 0.10, s * 0.14)
        ..close();
    }

    // Body + proud neck + Secretarybird crest feathers + curved beak + fanned tail
    final bodyPath = Path()
      // Crown / Secretarybird crest feathers swept back cleanly
      ..moveTo(-s * 0.02, -s * 0.64)
      ..lineTo(-s * 0.16, -s * 0.73)
      ..lineTo(-s * 0.06, -s * 0.60)
      ..lineTo(-s * 0.18, -s * 0.65)
      ..lineTo(-s * 0.07, -s * 0.54)
      // Head & hooked falcon beak facing right
      ..quadraticBezierTo(s * 0.04, -s * 0.65, s * 0.12, -s * 0.55)
      ..lineTo(s * 0.22, -s * 0.52)
      ..quadraticBezierTo(s * 0.18, -s * 0.45, s * 0.10, -s * 0.46)
      // Chest & torso
      ..cubicTo(s * 0.15, -s * 0.26, s * 0.14, s * 0.06, s * 0.06, s * 0.30)
      // Fanned tail feathers
      ..lineTo(s * 0.15, s * 0.58)
      ..lineTo(s * 0.05, s * 0.53)
      ..lineTo(0, s * 0.64)
      ..lineTo(-s * 0.05, s * 0.53)
      ..lineTo(-s * 0.15, s * 0.58)
      ..lineTo(-s * 0.06, s * 0.30)
      ..cubicTo(-s * 0.14, s * 0.06, -s * 0.14, -s * 0.28, -s * 0.02, -s * 0.54)
      ..close();

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.48)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);

    final falconShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white,
        _falconGold,
        Color(0xFFF59E0B),
      ],
    ).createShader(Rect.fromCircle(center: Offset.zero, radius: s));

    final falconFill = Paint()
      ..shader = falconShader
      ..style = PaintingStyle.fill;

    final falconStroke = Paint()
      ..color = const Color(0xFF0F172A).withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round;

    // Draw Left & Right flapping wings
    for (final dir in [-1.0, 1.0]) {
      canvas.save();
      canvas.rotate(dir * flapAngle);
      final wing = buildWing(dir);
      canvas.drawPath(wing, shadowPaint);
      canvas.drawPath(wing, falconFill);
      canvas.drawPath(wing, falconStroke);
      canvas.restore();
    }

    // Draw central body, crest, beak & tail
    canvas.drawPath(bodyPath, shadowPaint);
    canvas.drawPath(bodyPath, falconFill);
    canvas.drawPath(bodyPath, falconStroke);

    // Subtle chest shield accent + keen glowing falcon eye
    canvas.drawCircle(
      Offset(s * 0.055, -s * 0.535),
      math.max(1.8, s * 0.024),
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawCircle(
      Offset(s * 0.06, -s * 0.54),
      math.max(0.8, s * 0.01),
      Paint()..color = Colors.white,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SudanFalconOrbPainter oldDelegate) =>
      oldDelegate.orbitProgress != orbitProgress ||
      oldDelegate.waveProgress != waveProgress ||
      oldDelegate.state != state ||
      oldDelegate.micLevel != micLevel;
}
