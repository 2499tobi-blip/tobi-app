import 'dart:math' as math;

import 'package:flutter/material.dart';

class TobiCharacterIllustration extends StatelessWidget {
  const TobiCharacterIllustration({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'توبي، شخصية أنمي أصلية كاملة بقناع ورداء كحلي',
        child: const ExcludeSemantics(
          child: CustomPaint(
            painter: _TobiCharacterPainter(),
            child: SizedBox.expand(),
          ),
        ),
      );
}

class _TobiCharacterPainter extends CustomPainter {
  const _TobiCharacterPainter();

  static const _ink = Color(0xFF142332);
  static const _teal = Color(0xFF56BDB5);
  static const _gold = Color(0xFFFFC56E);
  static const _skin = Color(0xFFFFD8BD);
  static const _ivory = Color(0xFFFFF3D8);

  @override
  void paint(Canvas canvas, Size size) {
    const designSize = Size(360, 600);
    final scale = math.min(
      size.width / designSize.width,
      size.height / designSize.height,
    );
    canvas
      ..save()
      ..translate(
        (size.width - designSize.width * scale) / 2,
        (size.height - designSize.height * scale) / 2,
      )
      ..scale(scale);

    _drawAtmosphere(canvas);
    _drawCape(canvas);
    _drawLegs(canvas);
    _drawArms(canvas);
    _drawCoat(canvas);
    _drawHood(canvas);
    _drawFace(canvas);
    _drawHair(canvas);
    _drawEyes(canvas);
    _drawMask(canvas);
    _drawAccessories(canvas);

    canvas.restore();
  }

  void _drawAtmosphere(Canvas canvas) {
    final halo = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0x5577CEC5),
          Color(0x1D77CEC5),
          Color(0x0077CEC5),
        ],
      ).createShader(const Rect.fromLTWH(25, 14, 310, 570));
    canvas.drawOval(const Rect.fromLTWH(25, 14, 310, 570), halo);

    final ring = Paint()
      ..color = const Color(0x3673A8AA)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawArc(
      const Rect.fromLTWH(23, 45, 314, 435),
      -2.45,
      1.08,
      false,
      ring,
    );
    canvas.drawArc(
      const Rect.fromLTWH(23, 45, 314, 435),
      0.48,
      1.08,
      false,
      ring,
    );
    _star(canvas, const Offset(45, 157), 8, const Color(0xFFFFD78C));
    _star(canvas, const Offset(319, 202), 7, const Color(0xFF77D8CC));
    _star(canvas, const Offset(53, 360), 5, const Color(0xFF77D8CC));
    _star(canvas, const Offset(309, 420), 6, const Color(0xFFFFD78C));

    final motes = Paint()..color = const Color(0x8879B9B5);
    for (final point in const [
      Offset(69, 222),
      Offset(290, 142),
      Offset(45, 291),
      Offset(321, 327),
      Offset(75, 430),
      Offset(283, 472),
      Offset(111, 92),
      Offset(257, 65),
    ]) {
      canvas.drawCircle(point, 1.7, motes);
    }
  }

  void _drawCape(Canvas canvas) {
    final cape = Path()
      ..moveTo(128, 198)
      ..cubicTo(105, 207, 89, 226, 81, 259)
      ..cubicTo(65, 322, 58, 392, 43, 468)
      ..cubicTo(62, 489, 83, 498, 106, 499)
      ..cubicTo(120, 477, 131, 452, 141, 431)
      ..cubicTo(148, 472, 157, 493, 180, 509)
      ..cubicTo(203, 493, 212, 472, 219, 431)
      ..cubicTo(229, 452, 240, 477, 254, 499)
      ..cubicTo(277, 498, 298, 489, 317, 468)
      ..cubicTo(302, 392, 295, 322, 279, 259)
      ..cubicTo(271, 226, 255, 207, 232, 198)
      ..close();
    canvas.drawShadow(cape, const Color(0x66334451), 18, true);
    _fill(
      canvas,
      cape,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF35566B),
          Color(0xFF253E53),
          Color(0xFF172B3D),
        ],
      ),
      outline: _ink,
      strokeWidth: 4,
    );

    canvas
      ..save()
      ..clipPath(cape);
    final folds = Paint()
      ..color = const Color(0x554F8190)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    final foldLines = Path()
      ..moveTo(89, 265)
      ..cubicTo(76, 329, 73, 399, 58, 461)
      ..moveTo(108, 255)
      ..cubicTo(103, 318, 105, 382, 92, 472)
      ..moveTo(271, 255)
      ..cubicTo(276, 318, 274, 382, 287, 472)
      ..moveTo(290, 265)
      ..cubicTo(303, 329, 306, 399, 321, 461)
      ..moveTo(132, 274)
      ..cubicTo(129, 325, 135, 376, 146, 418)
      ..moveTo(228, 274)
      ..cubicTo(231, 325, 225, 376, 214, 418);
    canvas.drawPath(foldLines, folds);

    final seam = Paint()
      ..color = const Color(0xBB80BEB6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final seams = Path()
      ..moveTo(80, 267)
      ..cubicTo(69, 344, 64, 414, 51, 465)
      ..moveTo(280, 267)
      ..cubicTo(291, 344, 296, 414, 309, 465)
      ..moveTo(58, 470)
      ..cubicTo(78, 489, 91, 491, 104, 489)
      ..moveTo(302, 489)
      ..cubicTo(289, 491, 276, 489, 256, 470);
    canvas.drawPath(seams, seam);

    final stitching = Paint()
      ..color = const Color(0xAA9CC8BC)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 11; index++) {
      final y = 321.0 + index * 12;
      canvas.drawLine(Offset(72, y), Offset(78, y + 3), stitching);
      canvas.drawLine(Offset(288, y), Offset(282, y + 3), stitching);
    }
    canvas.restore();

    _drawCrest(canvas, const Offset(180, 462), 16);
  }

  void _drawLegs(Canvas canvas) {
    final trousersLeft = Path()
      ..moveTo(145, 399)
      ..cubicTo(141, 430, 137, 475, 139, 531)
      ..lineTo(174, 536)
      ..cubicTo(184, 492, 183, 447, 183, 410)
      ..close();
    final trousersRight = Path()
      ..moveTo(177, 410)
      ..cubicTo(177, 447, 176, 492, 186, 536)
      ..lineTo(221, 531)
      ..cubicTo(223, 475, 219, 430, 215, 399)
      ..close();
    _fill(
      canvas,
      trousersLeft,
      const LinearGradient(
        colors: [Color(0xFF354D62), Color(0xFF1A2E41)],
      ),
      outline: _ink,
      strokeWidth: 3,
    );
    _fill(
      canvas,
      trousersRight,
      const LinearGradient(
        colors: [Color(0xFF314A5E), Color(0xFF192D40)],
      ),
      outline: _ink,
      strokeWidth: 3,
    );

    final seam = Paint()
      ..color = const Color(0x7787A7A4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawLine(const Offset(160, 420), const Offset(156, 513), seam);
    canvas.drawLine(const Offset(200, 420), const Offset(204, 513), seam);

    final kneePad = Paint()
      ..color = const Color(0xFF21394B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawOval(const Rect.fromLTRB(143, 466, 173, 491), kneePad);
    canvas.drawOval(const Rect.fromLTRB(187, 466, 217, 491), kneePad);
    canvas.drawLine(
      const Offset(148, 478),
      const Offset(168, 478),
      kneePad,
    );
    canvas.drawLine(
      const Offset(192, 478),
      const Offset(212, 478),
      kneePad,
    );

    _drawBoot(canvas, const Rect.fromLTRB(128, 513, 178, 579), false);
    _drawBoot(canvas, const Rect.fromLTRB(182, 513, 232, 579), true);

    final groundShadow = Paint()
      ..color = const Color(0x30233645)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    canvas.drawOval(const Rect.fromLTRB(112, 574, 248, 592), groundShadow);
  }

  void _drawBoot(Canvas canvas, Rect rect, bool mirrored) {
    final boot = Path()
      ..moveTo(rect.left + 12, rect.top)
      ..lineTo(rect.right - 11, rect.top)
      ..lineTo(rect.right - 10, rect.bottom - 20)
      ..cubicTo(
        rect.right + 4,
        rect.bottom - 11,
        rect.right + 1,
        rect.bottom - 2,
        rect.right - 11,
        rect.bottom - 1,
      )
      ..lineTo(rect.left + 8, rect.bottom - 1)
      ..cubicTo(
        rect.left - 2,
        rect.bottom - 4,
        rect.left + 1,
        rect.bottom - 15,
        rect.left + 12,
        rect.bottom - 20,
      )
      ..close();
    _fill(
      canvas,
      boot,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF425366), Color(0xFF172839)],
      ),
      outline: _ink,
      strokeWidth: 3,
    );

    final cuff = Path()
      ..moveTo(rect.left + 9, rect.top + 6)
      ..lineTo(rect.right - 8, rect.top + 6)
      ..lineTo(rect.right - 9, rect.top + 20)
      ..lineTo(rect.left + 10, rect.top + 20)
      ..close();
    _fill(
      canvas,
      cuff,
      const LinearGradient(
        colors: [Color(0xFF67828A), Color(0xFF30465A)],
      ),
      outline: const Color(0xFF172839),
      strokeWidth: 1.5,
    );
    final buckleCenter = Offset(
      mirrored ? rect.right - 18 : rect.left + 18,
      rect.top + 13,
    );
    canvas.drawCircle(buckleCenter, 3.5, Paint()..color = _gold);
    canvas.drawLine(
      Offset(rect.left + 16, rect.top + 28),
      Offset(rect.right - 14, rect.bottom - 10),
      Paint()
        ..color = const Color(0x88B5C9BE)
        ..strokeWidth = 1.4,
    );
    canvas.drawLine(
      Offset(rect.left + 8, rect.bottom - 7),
      Offset(rect.right - 8, rect.bottom - 7),
      Paint()
        ..color = const Color(0xFF111F2D)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawArms(Canvas canvas) {
    final leftArm = Path()
      ..moveTo(124, 222)
      ..cubicTo(105, 227, 94, 242, 92, 265)
      ..lineTo(76, 342)
      ..cubicTo(73, 358, 79, 372, 91, 375)
      ..cubicTo(103, 378, 110, 367, 114, 352)
      ..lineTo(139, 278)
      ..close();
    final rightArm = Path()
      ..moveTo(236, 222)
      ..cubicTo(255, 227, 266, 242, 268, 265)
      ..lineTo(284, 342)
      ..cubicTo(287, 358, 281, 372, 269, 375)
      ..cubicTo(257, 378, 250, 367, 246, 352)
      ..lineTo(221, 278)
      ..close();
    _fill(
      canvas,
      leftArm,
      const LinearGradient(
        colors: [Color(0xFF3D5A70), Color(0xFF1C3348)],
      ),
      outline: _ink,
      strokeWidth: 3,
    );
    _fill(
      canvas,
      rightArm,
      const LinearGradient(
        colors: [Color(0xFF3D5A70), Color(0xFF1C3348)],
      ),
      outline: _ink,
      strokeWidth: 3,
    );

    _drawSleeveMark(canvas, const Offset(96, 296), -1);
    _drawSleeveMark(canvas, const Offset(264, 296), 1);
    _drawGlove(canvas, const Offset(91, 372), -1);
    _drawGlove(canvas, const Offset(269, 372), 1);
  }

  void _drawSleeveMark(Canvas canvas, Offset center, int direction) {
    final band = Path()
      ..moveTo(center.dx - 11, center.dy - 17)
      ..lineTo(center.dx + 12, center.dy - 12)
      ..lineTo(center.dx + 8, center.dy + 15)
      ..lineTo(center.dx - 15, center.dy + 10)
      ..close();
    _fill(
      canvas,
      band,
      const LinearGradient(
        colors: [Color(0xFF8A657D), Color(0xFF624A69)],
      ),
      outline: const Color(0xFF182A3A),
      strokeWidth: 1.5,
    );
    final thread = Paint()
      ..color = const Color(0xFFB88C79)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 3; index++) {
      final y = center.dy - 9 + index * 8;
      canvas.drawLine(
        Offset(center.dx - 6, y),
        Offset(center.dx + 5, y + 2),
        thread,
      );
    }
    canvas.drawCircle(
      Offset(center.dx + direction * 17, center.dy + 15),
      2,
      Paint()..color = _gold,
    );
  }

  void _drawGlove(Canvas canvas, Offset wrist, int direction) {
    final glove = Path()
      ..moveTo(wrist.dx - 10, wrist.dy - 8)
      ..cubicTo(
        wrist.dx - 12,
        wrist.dy + 4,
        wrist.dx - 12,
        wrist.dy + 16,
        wrist.dx - 7,
        wrist.dy + 19,
      )
      ..lineTo(wrist.dx + 7, wrist.dy + 19)
      ..cubicTo(
        wrist.dx + 12,
        wrist.dy + 14,
        wrist.dx + 12,
        wrist.dy + 3,
        wrist.dx + 10,
        wrist.dy - 8,
      )
      ..close();
    _fill(
      canvas,
      glove,
      const LinearGradient(
        colors: [Color(0xFFFFE3C9), Color(0xFFD8A68E)],
      ),
      outline: _ink,
      strokeWidth: 2,
    );
    canvas.drawLine(
      Offset(wrist.dx - 8, wrist.dy - 3),
      Offset(wrist.dx + 8, wrist.dy - 3),
      Paint()
        ..color = _gold
        ..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(wrist.dx + direction * 4, wrist.dy + 5),
      Offset(wrist.dx + direction * 4, wrist.dy + 15),
      Paint()
        ..color = const Color(0x778C645C)
        ..strokeWidth = 1,
    );
  }

  void _drawCoat(Canvas canvas) {
    final tunic = Path()
      ..moveTo(139, 214)
      ..cubicTo(149, 204, 163, 201, 180, 201)
      ..cubicTo(197, 201, 211, 204, 221, 214)
      ..lineTo(242, 259)
      ..lineTo(229, 286)
      ..lineTo(222, 408)
      ..cubicTo(198, 424, 162, 424, 138, 408)
      ..lineTo(131, 286)
      ..lineTo(118, 259)
      ..close();
    _fill(
      canvas,
      tunic,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF557084), Color(0xFF324B61), Color(0xFF1A3044)],
      ),
      outline: _ink,
      strokeWidth: 3.5,
    );

    final lapelLeft = Path()
      ..moveTo(136, 218)
      ..lineTo(180, 253)
      ..lineTo(163, 284)
      ..lineTo(131, 257)
      ..close();
    final lapelRight = Path()
      ..moveTo(224, 218)
      ..lineTo(180, 253)
      ..lineTo(197, 284)
      ..lineTo(229, 257)
      ..close();
    _fill(
      canvas,
      lapelLeft,
      const LinearGradient(
        colors: [Color(0xFF233F53), Color(0xFF172B3D)],
      ),
      outline: const Color(0xFF172A3B),
      strokeWidth: 2,
    );
    _fill(
      canvas,
      lapelRight,
      const LinearGradient(
        colors: [Color(0xFF233F53), Color(0xFF172B3D)],
      ),
      outline: const Color(0xFF172A3B),
      strokeWidth: 2,
    );
    _drawCrest(canvas, const Offset(180, 272), 10);

    final coatSeam = Paint()
      ..color = const Color(0xFF81A8A5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final seams = Path()
      ..moveTo(139, 294)
      ..cubicTo(141, 330, 141, 370, 145, 399)
      ..moveTo(221, 294)
      ..cubicTo(219, 330, 219, 370, 215, 399);
    canvas.drawPath(seams, coatSeam);

    final buttons = Paint()..color = _gold;
    for (final point in const [
      Offset(159, 310),
      Offset(201, 310),
      Offset(159, 337),
      Offset(201, 337),
      Offset(159, 364),
      Offset(201, 364),
    ]) {
      canvas.drawCircle(point, 3.1, buttons);
      canvas.drawCircle(
        point,
        1.1,
        Paint()..color = const Color(0xFF855D59),
      );
    }

    final belt = RRect.fromRectAndRadius(
      const Rect.fromLTRB(135, 391, 225, 419),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      belt,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF775B54), Color(0xFF453A3C)],
        ).createShader(const Rect.fromLTRB(135, 391, 225, 419)),
    );
    canvas.drawRRect(
      belt,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final buckle = RRect.fromRectAndRadius(
      const Rect.fromLTRB(169, 394, 191, 416),
      const Radius.circular(4),
    );
    canvas.drawRRect(buckle, Paint()..color = _gold);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(173, 398, 187, 412),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF536E6D),
    );

    _drawPouch(canvas, const Rect.fromLTRB(119, 385, 143, 421));
    _drawPouch(canvas, const Rect.fromLTRB(217, 385, 241, 421));
    _drawCollar(canvas);
  }

  void _drawPouch(Canvas canvas, Rect rect) {
    final pouch = RRect.fromRectAndRadius(rect, const Radius.circular(5));
    canvas.drawRRect(
      pouch,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF546575), Color(0xFF26394A)],
        ).createShader(rect),
    );
    canvas.drawRRect(
      pouch,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(rect.left + 3, rect.top + 9),
      Offset(rect.right - 3, rect.top + 9),
      Paint()
        ..color = _gold
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      Offset(rect.center.dx, rect.top + 20),
      2,
      Paint()..color = _teal,
    );
  }

  void _drawCollar(Canvas canvas) {
    final collar = Path()
      ..moveTo(143, 208)
      ..lineTo(180, 246)
      ..lineTo(217, 208)
      ..lineTo(204, 271)
      ..lineTo(180, 289)
      ..lineTo(156, 271)
      ..close();
    _fill(
      canvas,
      collar,
      const LinearGradient(
        colors: [Color(0xFF182F42), Color(0xFF314D60)],
      ),
      outline: _ink,
      strokeWidth: 2.5,
    );
    final trim = Path()
      ..moveTo(152, 238)
      ..lineTo(180, 266)
      ..lineTo(208, 238);
    canvas.drawPath(
      trim,
      Paint()
        ..color = _teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(180, 280), 5, Paint()..color = _gold);
    canvas.drawCircle(
      const Offset(180, 280),
      2,
      Paint()..color = const Color(0xFF76504F),
    );
  }

  void _drawHood(Canvas canvas) {
    final hood = Path()
      ..moveTo(129, 219)
      ..cubicTo(101, 194, 91, 154, 97, 105)
      ..cubicTo(103, 50, 133, 18, 180, 17)
      ..cubicTo(227, 18, 257, 50, 263, 105)
      ..cubicTo(269, 154, 259, 194, 231, 219)
      ..lineTo(218, 191)
      ..lineTo(142, 191)
      ..close();
    _fill(
      canvas,
      hood,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF426478), Color(0xFF273F54), Color(0xFF172C40)],
      ),
      outline: _ink,
      strokeWidth: 5,
    );

    canvas
      ..save()
      ..clipPath(hood);
    final hoodFolds = Paint()
      ..color = const Color(0x554D7B89)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final folds = Path()
      ..moveTo(108, 106)
      ..cubicTo(101, 148, 112, 189, 140, 211)
      ..moveTo(252, 106)
      ..cubicTo(259, 148, 248, 189, 220, 211);
    canvas.drawPath(folds, hoodFolds);

    final stitches = Paint()
      ..color = const Color(0xBB87B6B2)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 7; index++) {
      final y = 114.0 + index * 11;
      canvas.drawLine(Offset(101, y), Offset(106, y + 3), stitches);
      canvas.drawLine(Offset(259, y), Offset(254, y + 3), stitches);
    }
    canvas.restore();

    final innerRim = Path()
      ..moveTo(128, 196)
      ..cubicTo(110, 164, 112, 106, 133, 68)
      ..cubicTo(145, 48, 162, 39, 180, 38)
      ..cubicTo(198, 39, 215, 48, 227, 68)
      ..cubicTo(248, 106, 250, 164, 232, 196);
    canvas.drawPath(
      innerRim,
      Paint()
        ..color = const Color(0xFF6CC4B9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    final crest = Path()
      ..moveTo(180, 36)
      ..lineTo(194, 53)
      ..lineTo(180, 72)
      ..lineTo(166, 53)
      ..close();
    _fill(
      canvas,
      crest,
      const LinearGradient(
        colors: [Color(0xFFFFD98A), Color(0xFFC68758)],
      ),
      outline: const Color(0xFF775441),
      strokeWidth: 1.4,
    );
    canvas.drawCircle(const Offset(180, 53), 3, Paint()..color = _ivory);
  }

  void _drawFace(Canvas canvas) {
    final ears = Paint()..color = const Color(0xFFE9B49A);
    canvas.drawOval(const Rect.fromLTRB(122, 112, 147, 159), ears);
    canvas.drawOval(const Rect.fromLTRB(213, 112, 238, 159), ears);
    canvas.drawOval(
      const Rect.fromLTRB(128, 124, 141, 151),
      Paint()..color = const Color(0xFFC88679),
    );
    canvas.drawOval(
      const Rect.fromLTRB(219, 124, 232, 151),
      Paint()..color = const Color(0xFFC88679),
    );

    final face = Path()
      ..moveTo(133, 78)
      ..cubicTo(142, 55, 160, 48, 180, 48)
      ..cubicTo(200, 48, 218, 55, 227, 78)
      ..lineTo(222, 154)
      ..cubicTo(217, 184, 202, 202, 180, 205)
      ..cubicTo(158, 202, 143, 184, 138, 154)
      ..close();
    canvas.drawShadow(face, const Color(0x55304750), 8, false);
    _fill(
      canvas,
      face,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFE6CE), _skin, Color(0xFFE1AA92)],
      ),
    );

    final shade = Paint()
      ..color = const Color(0x2F995E59)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final contours = Path()
      ..moveTo(139, 91)
      ..cubicTo(134, 122, 139, 156, 151, 174)
      ..moveTo(221, 91)
      ..cubicTo(226, 122, 221, 156, 209, 174);
    canvas.drawPath(contours, shade);

    final blush = Paint()
      ..color = const Color(0x36D77C77)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(const Rect.fromLTRB(140, 146, 165, 163), blush);
    canvas.drawOval(const Rect.fromLTRB(195, 146, 220, 163), blush);
  }

  void _drawHair(Canvas canvas) {
    final hair = Path()
      ..moveTo(129, 134)
      ..cubicTo(119, 95, 125, 53, 151, 37)
      ..cubicTo(168, 24, 193, 26, 207, 35)
      ..cubicTo(232, 26, 251, 49, 255, 80)
      ..lineTo(246, 135)
      ..lineTo(229, 111)
      ..lineTo(216, 137)
      ..lineTo(199, 106)
      ..lineTo(181, 139)
      ..lineTo(164, 108)
      ..lineTo(147, 137)
      ..close();
    _fill(
      canvas,
      hair,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFD5F0E3), Color(0xFF81CFC2), Color(0xFF39818A)],
      ),
      outline: const Color(0xFF27535A),
      strokeWidth: 3,
    );

    final fringe = Path()
      ..moveTo(138, 79)
      ..cubicTo(157, 48, 202, 38, 229, 63)
      ..cubicTo(210, 62, 192, 72, 179, 90)
      ..cubicTo(164, 109, 148, 121, 131, 122)
      ..cubicTo(143, 107, 145, 91, 138, 79)
      ..close();
    canvas.drawPath(fringe, Paint()..color = const Color(0xFFDDF2E6));

    canvas
      ..save()
      ..clipPath(hair);
    final strands = Paint()
      ..color = const Color(0x67417D80)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    final lines = Path()
      ..moveTo(132, 112)
      ..cubicTo(143, 70, 167, 45, 190, 37)
      ..moveTo(151, 124)
      ..cubicTo(164, 83, 185, 57, 211, 46)
      ..moveTo(173, 127)
      ..cubicTo(185, 87, 206, 66, 231, 57)
      ..moveTo(195, 126)
      ..cubicTo(208, 91, 228, 75, 245, 76)
      ..moveTo(217, 126)
      ..cubicTo(231, 101, 242, 91, 251, 94)
      ..moveTo(126, 91)
      ..cubicTo(132, 57, 150, 39, 172, 33);
    canvas.drawPath(lines, strands);

    final shine = Paint()
      ..color = const Color(0xFFD9F6E8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final highlights = Path()
      ..moveTo(147, 78)
      ..cubicTo(160, 53, 178, 43, 196, 39)
      ..moveTo(174, 93)
      ..cubicTo(188, 69, 206, 55, 223, 52)
      ..moveTo(217, 92)
      ..cubicTo(229, 78, 238, 72, 245, 74);
    canvas.drawPath(highlights, shine);
    canvas.restore();

    final looseLock = Path()
      ..moveTo(236, 83)
      ..cubicTo(251, 95, 252, 124, 240, 147)
      ..lineTo(229, 157)
      ..lineTo(231, 120)
      ..lineTo(220, 106)
      ..close();
    canvas.drawPath(looseLock, Paint()..color = const Color(0xFF58AAA8));

    final glint = Paint()
      ..color = const Color(0xFFE7F8E8)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(231, 94), const Offset(239, 106), glint);
    canvas.drawLine(const Offset(152, 67), const Offset(170, 52), glint);
  }

  void _drawEyes(Canvas canvas) {
    _drawEye(canvas, const Offset(160, 124), false);
    _drawEye(canvas, const Offset(200, 124), true);

    final brows = Paint()
      ..color = const Color(0xFF34535A)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(143, 109), const Offset(168, 106), brows);
    canvas.drawLine(const Offset(192, 106), const Offset(217, 109), brows);
  }

  void _drawEye(Canvas canvas, Offset center, bool mirrored) {
    final socketShadow = Paint()
      ..color = const Color(0x3373444A)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawOval(
      Rect.fromCenter(center: center.translate(0, 3), width: 36, height: 24),
      socketShadow,
    );

    final white = Path()
      ..moveTo(center.dx - 15, center.dy)
      ..quadraticBezierTo(center.dx, center.dy - 13, center.dx + 15, center.dy)
      ..quadraticBezierTo(center.dx + 11, center.dy + 13, center.dx, center.dy + 13)
      ..quadraticBezierTo(center.dx - 11, center.dy + 13, center.dx - 15, center.dy)
      ..close();
    canvas.drawPath(white, Paint()..color = const Color(0xFFFFF8E9));
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 13, height: 17),
      Paint()..color = const Color(0xFF57968B),
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 7, height: 12),
      Paint()..color = const Color(0xFF172936),
    );
    canvas.drawCircle(
      Offset(center.dx + (mirrored ? -2 : 2), center.dy - 4),
      2.7,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(center.dx + (mirrored ? 4 : -4), center.dy + 3),
      1.2,
      Paint()..color = const Color(0xFFB5E5D2),
    );

    final lashes = Paint()
      ..color = const Color(0xFF263D44)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final direction = mirrored ? -1.0 : 1.0;
    canvas.drawLine(
      Offset(center.dx + direction * 11, center.dy - 7),
      Offset(center.dx + direction * 16, center.dy - 11),
      lashes,
    );
    canvas.drawLine(
      Offset(center.dx + direction * 15, center.dy - 2),
      Offset(center.dx + direction * 19, center.dy - 3),
      lashes,
    );
  }

  void _drawMask(Canvas canvas) {
    final mask = Path()
      ..moveTo(136, 139)
      ..cubicTo(150, 151, 165, 155, 180, 155)
      ..cubicTo(195, 155, 210, 151, 224, 139)
      ..lineTo(217, 171)
      ..cubicTo(207, 188, 195, 195, 180, 197)
      ..cubicTo(165, 195, 153, 188, 143, 171)
      ..close();
    canvas.drawShadow(mask, const Color(0x66304750), 5, false);
    _fill(
      canvas,
      mask,
      const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF5DF), Color(0xFFE2DDCA), Color(0xFFC8CBBE)],
      ),
      outline: const Color(0xFF41696C),
      strokeWidth: 2.5,
    );

    canvas
      ..save()
      ..clipPath(mask);
    final engraving = Paint()
      ..color = const Color(0x66728D83)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final etch = Path()
      ..moveTo(140, 149)
      ..cubicTo(149, 158, 154, 169, 154, 178)
      ..moveTo(220, 149)
      ..cubicTo(211, 158, 206, 169, 206, 178)
      ..moveTo(150, 180)
      ..cubicTo(162, 189, 169, 191, 180, 192)
      ..moveTo(210, 180)
      ..cubicTo(198, 189, 191, 191, 180, 192);
    canvas.drawPath(etch, engraving);

    final highlight = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(151, 153), const Offset(164, 159), highlight);
    canvas.drawLine(const Offset(196, 159), const Offset(209, 153), highlight);
    canvas.restore();

    final bridge = Path()
      ..moveTo(180, 150)
      ..lineTo(190, 168)
      ..lineTo(180, 174)
      ..lineTo(170, 168)
      ..close();
    _fill(
      canvas,
      bridge,
      const LinearGradient(
        colors: [Color(0xFF6FA39A), Color(0xFF385F63)],
      ),
      outline: const Color(0xFF966E50),
      strokeWidth: 1.5,
    );
    _star(canvas, const Offset(180, 184), 5.5, const Color(0xFFB98053));
    canvas.drawCircle(const Offset(151, 166), 2.3, Paint()..color = _teal);
    canvas.drawCircle(const Offset(209, 166), 2.3, Paint()..color = _teal);
  }

  void _drawAccessories(Canvas canvas) {
    _drawShoulderBadge(canvas, const Offset(99, 248));
    _drawShoulderBadge(canvas, const Offset(261, 248));
    _drawShoulderBadge(canvas, const Offset(97, 439));
    _drawShoulderBadge(canvas, const Offset(263, 439));

    final straps = Paint()
      ..color = const Color(0xFFC5A477)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(82, 365), const Offset(119, 397), straps);
    canvas.drawLine(const Offset(278, 365), const Offset(241, 397), straps);
    canvas.drawCircle(const Offset(117, 395), 3.5, Paint()..color = _gold);
    canvas.drawCircle(const Offset(243, 395), 3.5, Paint()..color = _gold);
  }

  void _drawShoulderBadge(Canvas canvas, Offset center) {
    canvas.drawCircle(center, 10, Paint()..color = const Color(0xFF152A3A));
    canvas.drawCircle(
      center,
      7.5,
      Paint()
        ..color = _gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    _star(canvas, center, 3.8, _teal);
  }

  void _drawCrest(Canvas canvas, Offset center, double radius) {
    final crest = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * 0.72, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * 0.72, center.dy)
      ..close();
    _fill(
      canvas,
      crest,
      const LinearGradient(
        colors: [Color(0xFFFFDB91), Color(0xFFCE8A59)],
      ),
      outline: const Color(0xFF715342),
      strokeWidth: 1.4,
    );
    canvas.drawCircle(
      center,
      radius * 0.2,
      Paint()..color = const Color(0xFFFEF3D5),
    );
  }

  void _fill(
    Canvas canvas,
    Path path,
    Gradient gradient, {
    Color? outline,
    double strokeWidth = 2,
  }) {
    canvas.drawPath(
      path,
      Paint()
        ..shader = gradient.createShader(path.getBounds())
        ..style = PaintingStyle.fill,
    );
    if (outline != null) {
      canvas.drawPath(
        path,
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  void _star(Canvas canvas, Offset center, double radius, Color color) {
    final path = Path();
    for (var index = 0; index < 8; index++) {
      final angle = index * math.pi / 4 - math.pi / 2;
      final distance = index.isEven ? radius : radius * 0.34;
      final point = Offset(
        center.dx + distance * math.cos(angle),
        center.dy + distance * math.sin(angle),
      );
      if (index == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TobiCharacterPainter oldDelegate) => false;
}
