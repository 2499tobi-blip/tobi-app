import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../local_api.dart';

typedef ConnectivityProbe = Future<bool> Function();

/// Animated launch screen featuring Tobi's Sudanese AI emblem:
/// 1) Each flag color flies in from an outside direction and meets in the center.
/// 2) Circuit traces pulse and reveal the crisp brand mark (`tobi_logo.png`).
/// 3) A playful secondary bounce, sheen sweep, and orbiting glow run while
///    checking connectivity, displaying for 5s (fast net) up to 7s (slow/offline).
class TobiSplashScreen extends StatefulWidget {
  const TobiSplashScreen({
    super.key,
    required this.child,
    this.minDuration = const Duration(seconds: 5),
    this.maxDuration = const Duration(seconds: 7),
    this.connectivityProbe,
  });

  final Widget child;
  final Duration minDuration;
  final Duration maxDuration;
  final ConnectivityProbe? connectivityProbe;

  @override
  State<TobiSplashScreen> createState() => _TobiSplashScreenState();
}

class _TobiSplashScreenState extends State<TobiSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _minTimer;
  Timer? _maxTimer;
  bool _minElapsed = false;
  bool _probeDone = false;
  bool _connected = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.maxDuration,
    )..forward();

    _minTimer = Timer(widget.minDuration, () {
      _minElapsed = true;
      _maybeComplete();
    });

    _maxTimer = Timer(widget.maxDuration, () {
      _probeDone = true;
      _minElapsed = true;
      _complete();
    });

    unawaited(_runConnectivityCheck());
  }

  Future<void> _runConnectivityCheck() async {
    final probe = widget.connectivityProbe ??
        () => LocalApiClient.instance.checkHealth();
    var ok = false;
    try {
      ok = await probe().timeout(
        widget.maxDuration - const Duration(milliseconds: 250),
        onTimeout: () => false,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _probeDone = true;
      _connected = ok;
    });
    _maybeComplete();
  }

  void _maybeComplete() {
    if (_minElapsed && _probeDone) {
      _complete();
    }
  }

  void _complete() {
    if (!mounted || _finished) return;
    setState(() => _finished = true);
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _maxTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 520),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _finished
          ? KeyedSubtree(key: const ValueKey('tobi_main'), child: widget.child)
          : KeyedSubtree(
              key: const ValueKey('tobi_splash'),
              child: _buildSplashBody(),
            ),
    );
  }

  Widget _buildSplashBody() {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F9),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.08),
            radius: 1.05,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFF5F7F9),
              Color(0xFFE7ECF2),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = _controller.value;
                // Stage timings (normalized across 7s animation timeline):
                // 0.00..0.33 (~2.3s): 4 colors converge from outside edges to center
                // 0.31..0.48 (~1.2s): center shockwave + circuit nodes + logo reveal
                // 0.48..1.00 (~3.6s): playful secondary bounce, sheen & orbiting particles
                final convergeT = Curves.easeOutBack.transform(
                  (t / 0.33).clamp(0.0, 1.0),
                );
                final circuitT = Curves.easeOutCubic.transform(
                  ((t - 0.28) / 0.17).clamp(0.0, 1.0),
                );
                final rippleT = ((t - 0.31) / 0.22).clamp(0.0, 1.0);
                final logoReveal = Curves.easeInOut.transform(
                  ((t - 0.38) / 0.14).clamp(0.0, 1.0),
                );
                final playPhase = ((t - 0.45) / 0.55).clamp(0.0, 1.0);

                // Cute secondary bounce + gentle tilt after colors meet
                final bounceY = playPhase > 0
                    ? math.sin(playPhase * math.pi * 4.5) *
                        (1.0 - playPhase * 0.25) *
                        10.0
                    : 0.0;
                final tilt = playPhase > 0
                    ? math.sin(playPhase * math.pi * 3.0) * 0.035
                    : 0.0;
                final popScale = t >= 0.32 && t <= 0.46
                    ? 1.0 + math.sin(((t - 0.32) / 0.14) * math.pi) * 0.08
                    : (playPhase > 0
                        ? 1.0 + math.sin(playPhase * math.pi * 4.5) * 0.025
                        : 1.0);
                final sheenPos = ((t - 0.50) / 0.35).clamp(-0.2, 1.4);

                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(flex: 2),
                    SizedBox(
                      width: 290,
                      height: 290,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Ambient pulsing aura ring
                          Opacity(
                            opacity: (0.28 + 0.25 * circuitT).clamp(0.0, 0.7),
                            child: Transform.scale(
                              scale: 0.85 +
                                  0.18 * circuitT +
                                  math.sin(t * math.pi * 6) * 0.03,
                              child: Container(
                                width: 240,
                                height: 240,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      const Color(0xFF007A33)
                                          .withValues(alpha: 0.10),
                                      const Color(0xFFD21034)
                                          .withValues(alpha: 0.07),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Dual counter-rotating luminous halo rings
                          Opacity(
                            opacity: (0.20 + 0.45 * circuitT).clamp(0.0, 0.7),
                            child: CustomPaint(
                              size: const Size(290, 290),
                              painter: _SplashHaloRingsPainter(
                                progress: t,
                                reveal: circuitT,
                              ),
                            ),
                          ),
                          // Orbiting colorful sparkles during secondary cute animation
                          if (playPhase > 0)
                            CustomPaint(
                              size: const Size(290, 290),
                              painter: _CuteOrbitSparklesPainter(
                                phase: playPhase,
                                alpha: Curves.easeIn
                                    .transform((playPhase / 0.25).clamp(0.0, 1.0)),
                              ),
                            ),
                          // Converging Sudanese flag pieces -> crisp uploaded logo + sheen
                          Transform.translate(
                            offset: Offset(0, bounceY),
                            child: Transform.rotate(
                              angle: tilt,
                              child: Transform.scale(
                                scale: popScale,
                                child: SizedBox(
                                  width: 248,
                                  height: 248,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      if (logoReveal < 0.99)
                                        Opacity(
                                          opacity: (1.0 - logoReveal).clamp(0.0, 1.0),
                                          child: CustomPaint(
                                            size: const Size(248, 248),
                                            painter: _SudaneseConvergeLogoPainter(
                                              convergeT: convergeT,
                                              circuitT: circuitT,
                                              rippleT: rippleT,
                                            ),
                                          ),
                                        ),
                                      if (logoReveal > 0.01)
                                        Opacity(
                                          opacity: logoReveal,
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(36),
                                            child: Stack(
                                              children: [
                                                Image.asset(
                                                  'assets/branding/tobi_logo.png',
                                                  width: 248,
                                                  height: 248,
                                                  fit: BoxFit.contain,
                                                  errorBuilder: (_, __, ___) =>
                                                      CustomPaint(
                                                    size: const Size(248, 248),
                                                    painter:
                                                        _SudaneseConvergeLogoPainter(
                                                      convergeT: 1.0,
                                                      circuitT: 1.0,
                                                      rippleT: 1.0,
                                                    ),
                                                  ),
                                                ),
                                                if (sheenPos > 0.0 && sheenPos < 1.2)
                                                  Positioned.fill(
                                                    child: IgnorePointer(
                                                      child: CustomPaint(
                                                        painter: _SheenSweepPainter(
                                                          progress: sheenPos,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(flex: 2),
                    SizedBox(
                      width: 140,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (t / 0.78).clamp(0.05, 1.0),
                          minHeight: 4,
                          backgroundColor: const Color(0xFFE2E8F0),
                          color: _probeDone && _connected
                              ? const Color(0xFF007A33)
                              : const Color(0xFFD21034),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SudaneseConvergeLogoPainter extends CustomPainter {
  const _SudaneseConvergeLogoPainter({
    required this.convergeT,
    required this.circuitT,
    required this.rippleT,
  });

  final double convergeT;
  final double circuitT;
  final double rippleT;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final inv = 1.0 - convergeT;

    // 1. Center shockwave once converged
    if (rippleT > 0.0 && rippleT < 1.0) {
      final ringPaint = Paint()
        ..color = const Color(0xFF007A33)
            .withValues(alpha: (1.0 - rippleT) * 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * (1.0 - rippleT * 0.5);
      canvas.drawCircle(
        Offset(w * 0.50, h * 0.39),
        w * (0.14 + rippleT * 0.38),
        ringPaint,
      );
    }

    // Helper for drawing soft motion trail + path
    void drawStripe(Path path, Offset offset, Color color, {bool hasBorder = false}) {
      canvas.save();
      canvas.translate(offset.dx, offset.dy);
      if (inv.abs() > 0.04) {
        final trailPaint = Paint()
          ..color = color.withValues(alpha: (0.20 * inv.abs()).clamp(0.0, 0.28));
        canvas.save();
        canvas.translate(-offset.dx * 0.14, -offset.dy * 0.14);
        canvas.drawPath(path, trailPaint);
        canvas.restore();
      }
      if (hasBorder) {
        canvas.drawShadow(path, Colors.black.withValues(alpha: 0.18), 5, false);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill,
      );
      if (hasBorder) {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFE2E8F0)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
      canvas.restore();
    }

    // Exact flag proportions matching assets/branding/tobi_logo.png
    // Red stripe (flies in from Top-Right)
    final redPath = Path()
      ..moveTo(w * 0.31, h * 0.275)
      ..lineTo(w * 0.76, h * 0.275)
      ..quadraticBezierTo(w * 0.74, h * 0.355, w * 0.65, h * 0.355)
      ..lineTo(w * 0.415, h * 0.355)
      ..close();
    drawStripe(
      redPath,
      Offset(w * 0.85 * inv, -h * 0.62 * inv),
      const Color(0xFFCF1B28),
    );

    // White middle stripe (flies in from Top)
    final whitePath = Path()
      ..moveTo(w * 0.425, h * 0.362)
      ..lineTo(w * 0.73, h * 0.362)
      ..quadraticBezierTo(w * 0.70, h * 0.432, w * 0.635, h * 0.432)
      ..lineTo(w * 0.425, h * 0.432)
      ..lineTo(w * 0.478, h * 0.397)
      ..close();
    drawStripe(
      whitePath,
      Offset(w * 0.18 * inv, -h * 0.78 * inv),
      const Color(0xFFFFFFFF),
      hasBorder: true,
    );

    // Black bottom stripe (flies in from Bottom-Right)
    final blackPath = Path()
      ..moveTo(w * 0.41, h * 0.439)
      ..lineTo(w * 0.68, h * 0.439)
      ..quadraticBezierTo(w * 0.655, h * 0.515, w * 0.565, h * 0.515)
      ..lineTo(w * 0.31, h * 0.515)
      ..close();
    drawStripe(
      blackPath,
      Offset(w * 0.82 * inv, h * 0.65 * inv),
      const Color(0xFF111315),
    );

    // Green left triangle (flies in from Far Left)
    final greenPath = Path()
      ..moveTo(w * 0.255, h * 0.22)
      ..lineTo(w * 0.468, h * 0.397)
      ..lineTo(w * 0.255, h * 0.555)
      ..close();
    drawStripe(
      greenPath,
      Offset(-w * 0.88 * inv, h * 0.08 * inv),
      const Color(0xFF007A33),
    );

    // 2. Animated AI circuit lines & glowing terminal dots on the 3 stripes
    if (circuitT > 0.01) {
      void drawCircuit(double yFrac, double startX, double endX, Color dotColor, Color lineColor) {
        final y = h * yFrac;
        final x0 = w * startX;
        final x1 = x0 + (w * (endX - startX)) * circuitT;
        final linePaint = Paint()
          ..shader = LinearGradient(
            colors: [lineColor.withValues(alpha: 0.0), lineColor],
          ).createShader(Rect.fromLTRB(x0, y - 2, x1 + 1, y + 2))
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(x0, y), Offset(x1, y), linePaint);
        if (circuitT > 0.25) {
          final r = 4.6 * ((circuitT - 0.25) / 0.75).clamp(0.0, 1.0);
          canvas.drawCircle(
            Offset(x1, y),
            r + 2.5,
            Paint()..color = dotColor.withValues(alpha: 0.28),
          );
          canvas.drawCircle(Offset(x1, y), r, Paint()..color = dotColor);
        }
      }

      drawCircuit(0.315, 0.50, 0.65, Colors.white, Colors.white);
      drawCircuit(0.397, 0.53, 0.745, const Color(0xFF334155), const Color(0xFF475569));
      drawCircuit(0.476, 0.48, 0.695, const Color(0xFF3B6E73), const Color(0xFF4E868C));
    }
  }

  @override
  bool shouldRepaint(covariant _SudaneseConvergeLogoPainter oldDelegate) =>
      oldDelegate.convergeT != convergeT ||
      oldDelegate.circuitT != circuitT ||
      oldDelegate.rippleT != rippleT;
}

class _CuteOrbitSparklesPainter extends CustomPainter {
  const _CuteOrbitSparklesPainter({required this.phase, required this.alpha});

  final double phase;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 - 6;
    const palette = [
      Color(0xFF007A33),
      Color(0xFFD21034),
      Color(0xFF0F172A),
      Color(0xFFF5B841),
      Color(0xFF14B8A6),
    ];
    for (var i = 0; i < 6; i++) {
      final angle = phase * math.pi * 2.4 + i * (math.pi * 2 / 6);
      final r = 114.0 + math.sin(phase * math.pi * 4 + i) * 10.0;
      final pt = Offset(cx + math.cos(angle) * r, cy + math.sin(angle) * r * 0.88);
      final color = palette[i % palette.length];
      final dotR = 3.2 + math.sin(phase * math.pi * 6 + i * 1.3) * 1.4;
      canvas.drawCircle(
        pt,
        dotR + 3.0,
        Paint()..color = color.withValues(alpha: 0.18 * alpha),
      );
      canvas.drawCircle(
        pt,
        dotR,
        Paint()..color = color.withValues(alpha: 0.85 * alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CuteOrbitSparklesPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.alpha != alpha;
}

class _SheenSweepPainter extends CustomPainter {
  const _SheenSweepPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width * progress;
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.36),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(Rect.fromLTWH(x - 60, 0, 120, size.height));
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(covariant _SheenSweepPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _SplashHaloRingsPainter extends CustomPainter {
  const _SplashHaloRingsPainter({
    required this.progress,
    required this.reveal,
  });

  final double progress;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width * 0.47;
    final innerR = size.width * 0.405;

    final sweepOuter = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        transform: GradientRotation(progress * math.pi * 4.5),
        colors: [
          const Color(0xFF007A33).withValues(alpha: 0.0),
          const Color(0xFF007A33).withValues(alpha: 0.55 * reveal),
          const Color(0xFFD21034).withValues(alpha: 0.42 * reveal),
          const Color(0xFF007A33).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: outerR));

    canvas.drawCircle(center, outerR, sweepOuter);

    final sweepInner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        transform: GradientRotation(-progress * math.pi * 3.2),
        colors: [
          Colors.transparent,
          const Color(0xFF00B4EE).withValues(alpha: 0.35 * reveal),
          const Color(0xFF1E293B).withValues(alpha: 0.16 * reveal),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: innerR));

    canvas.drawCircle(center, innerR, sweepInner);

    // Subtle floating ambient dots along outer ring
    for (int i = 0; i < 6; i++) {
      final a = progress * math.pi * 2.4 + (i * math.pi / 3);
      final pulse = 0.6 + 0.4 * math.sin(progress * math.pi * 8 + i);
      final p = Offset(
        center.dx + math.cos(a) * (outerR + 4 * pulse),
        center.dy + math.sin(a) * (outerR + 4 * pulse),
      );
      canvas.drawCircle(
        p,
        2.5 * pulse,
        Paint()
          ..color = (i.isEven
                  ? const Color(0xFF007A33)
                  : const Color(0xFFD21034))
              .withValues(alpha: 0.5 * reveal * pulse),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SplashHaloRingsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.reveal != reveal;
}
