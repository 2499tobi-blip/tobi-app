import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Decorative bespoke vector artwork rendered subtly behind each game card
/// in the Offline Games Arcade Hub so every card feels distinct and alive.
class GameCardArtPainter extends CustomPainter {
  const GameCardArtPainter({
    required this.gameId,
    required this.color,
    required this.isLight,
    required this.hovered,
  });

  final String gameId;
  final Color color;
  final bool isLight;
  final bool hovered;

  @override
  void paint(Canvas canvas, Size size) {
    final alphaBase = isLight ? (hovered ? 0.16 : 0.10) : (hovered ? 0.24 : 0.14);
    final strokePaint = Paint()
      ..color = color.withValues(alpha: alphaBase + 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()
      ..color = color.withValues(alpha: alphaBase)
      ..style = PaintingStyle.fill;

    switch (gameId) {
      case 'xo':
        final ox = size.width * 0.56;
        final oy = size.height * 0.14;
        final cell = size.height * 0.22;
        for (int i = 1; i <= 2; i++) {
          canvas.drawLine(
            Offset(ox + cell * i, oy),
            Offset(ox + cell * i, oy + cell * 3),
            strokePaint,
          );
          canvas.drawLine(
            Offset(ox, oy + cell * i),
            Offset(ox + cell * 3, oy + cell * i),
            strokePaint,
          );
        }
        canvas.drawCircle(
          Offset(ox + cell * 0.5, oy + cell * 0.5),
          cell * 0.26,
          strokePaint,
        );
        final cx = ox + cell * 1.5;
        final cy = oy + cell * 1.5;
        final r = cell * 0.24;
        canvas.drawLine(Offset(cx - r, cy - r), Offset(cx + r, cy + r), strokePaint);
        canvas.drawLine(Offset(cx + r, cy - r), Offset(cx - r, cy + r), strokePaint);
        break;

      case 'memory':
        canvas.save();
        canvas.translate(size.width * 0.72, size.height * 0.34);
        canvas.rotate(-0.22);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-26, -34, 44, 58),
            const Radius.circular(10),
          ),
          fillPaint,
        );
        canvas.rotate(0.38);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-12, -26, 44, 58),
            const Radius.circular(10),
          ),
          strokePaint,
        );
        canvas.restore();
        break;

      case 'snake':
        final path = Path()
          ..moveTo(size.width * 0.5, size.height * 0.58)
          ..cubicTo(
            size.width * 0.62,
            size.height * 0.14,
            size.width * 0.76,
            size.height * 0.68,
            size.width * 0.9,
            size.height * 0.28,
          );
        final snakePaint = Paint()
          ..color = color.withValues(alpha: alphaBase + 0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, snakePaint);
        canvas.drawCircle(
          Offset(size.width * 0.9, size.height * 0.28),
          5.5,
          fillPaint..color = color.withValues(alpha: alphaBase + 0.28),
        );
        break;

      case '2048':
        final tileSizes = [
          Rect.fromLTWH(size.width * 0.54, size.height * 0.12, 34, 34),
          Rect.fromLTWH(size.width * 0.72, size.height * 0.24, 40, 40),
          Rect.fromLTWH(size.width * 0.60, size.height * 0.42, 30, 30),
        ];
        for (int i = 0; i < tileSizes.length; i++) {
          final rr = RRect.fromRectAndRadius(tileSizes[i], const Radius.circular(9));
          canvas.drawRRect(rr, i == 1 ? fillPaint : strokePaint);
        }
        break;

      case 'guess':
        for (int row = 0; row < 3; row++) {
          for (int col = 0; col < 3; col++) {
            final cx = size.width * 0.58 + col * 20;
            final cy = size.height * 0.16 + row * 20;
            canvas.drawCircle(
              Offset(cx, cy),
              (row == 1 && col == 1) ? 7.0 : 4.5,
              (row + col).isEven ? fillPaint : strokePaint,
            );
          }
        }
        break;

      case 'scramble':
        canvas.save();
        canvas.translate(size.width * 0.72, size.height * 0.34);
        for (int i = -1; i <= 1; i++) {
          canvas.save();
          canvas.translate(i * 22.0, (i == 0 ? -10 : 6));
          canvas.rotate(i * 0.22);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(-14, -14, 28, 28),
              const Radius.circular(8),
            ),
            i == 0 ? fillPaint : strokePaint,
          );
          canvas.restore();
        }
        canvas.restore();
        break;

      case 'math':
        final cx = size.width * 0.74;
        final cy = size.height * 0.32;
        canvas.drawLine(Offset(cx - 18, cy), Offset(cx + 18, cy), strokePaint);
        canvas.drawLine(Offset(cx, cy - 18), Offset(cx, cy + 18), strokePaint);
        canvas.drawCircle(Offset(cx + 28, cy + 28), 16, strokePaint);
        canvas.drawLine(Offset(cx - 32, cy + 32), Offset(cx - 12, cy + 32), strokePaint);
        break;

      case 'reaction':
        final center = Offset(size.width * 0.75, size.height * 0.34);
        for (final r in [16.0, 30.0, 44.0]) {
          canvas.drawCircle(
            center,
            r,
            Paint()
              ..color = color.withValues(alpha: alphaBase * (1.2 - r / 52))
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0,
          );
        }
        _drawStar(canvas, center, 11, fillPaint);
        break;

      case 'rps':
        canvas.drawCircle(Offset(size.width * 0.68, size.height * 0.28), 22, fillPaint);
        canvas.drawCircle(Offset(size.width * 0.80, size.height * 0.44), 22, strokePaint);
        canvas.drawCircle(Offset(size.width * 0.62, size.height * 0.48), 16, strokePaint);
        break;

      case 'trivia':
      default:
        final center = Offset(size.width * 0.74, size.height * 0.34);
        canvas.drawCircle(center, 30, fillPaint);
        canvas.drawCircle(center, 42, strokePaint);
        final tp = TextPainter(
          text: TextSpan(
            text: '?',
            style: TextStyle(
              color: color.withValues(alpha: alphaBase + 0.34),
              fontSize: 38,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
        break;
    }
  }

  void _drawStar(Canvas canvas, Offset center, double outerR, Paint paint) {
    final path = Path();
    const points = 5;
    final innerR = outerR * 0.45;
    for (int i = 0; i < points * 2; i++) {
      final angle = (math.pi / points) * i - math.pi / 2;
      final r = i.isEven ? outerR : innerR;
      final pt = Offset(
        center.dx + math.cos(angle) * r,
        center.dy + math.sin(angle) * r,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant GameCardArtPainter oldDelegate) =>
      oldDelegate.gameId != gameId ||
      oldDelegate.color != color ||
      oldDelegate.isLight != isLight ||
      oldDelegate.hovered != hovered;
}
