import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tobi_character.dart';
import 'articulated_character_painter.dart';
import 'character_catalog.dart';
import 'character_motion.dart';

/// Full-figure animated illustration for any selected [TobiCharacter].
class CharacterIllustration extends StatelessWidget {
  const CharacterIllustration({
    super.key,
    required this.character,
    this.mood = CharacterMood.idle,
    this.questionContext,
    this.animate = true,
    this.preferPortrait4k = false,
    this.actionBurstToken = 0,
    this.animationSpeed = 1.0,
    this.onTap,
  });

  final TobiCharacter character;
  final CharacterMood mood;
  final String? questionContext;
  final bool animate;
  final bool preferPortrait4k;
  final int actionBurstToken;
  final double animationSpeed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (character.visualStyle == CharacterVisualStyle.tobiHero) {
      return TobiCharacterIllustration(
        mood: mood,
        questionContext: questionContext,
        animate: animate,
        preferPortrait4k: preferPortrait4k,
        actionBurstToken: actionBurstToken,
        animationSpeed: animationSpeed,
        onTap: onTap,
      );
    }
    return Semantics(
      image: true,
      label: '${character.name}، ${character.role}',
      child: ExcludeSemantics(
        child: ArticulatedCharacterView(
          character: character,
          mood: mood,
          questionContext: questionContext,
          animate: animate,
          preferPortrait4k: preferPortrait4k,
          actionBurstToken: actionBurstToken,
          animationSpeed: animationSpeed,
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Compact circular avatar badge for character strips, headers, and chat bubbles.
class CharacterPortraitAvatar extends StatelessWidget {
  const CharacterPortraitAvatar({
    super.key,
    required this.character,
    this.size = 38,
    this.selected = false,
  });

  final TobiCharacter character;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            character.surfaceTint,
            character.primaryColor.withValues(alpha: 0.22),
          ],
        ),
        border: Border.all(
          color: selected
              ? character.primaryColor
              : character.primaryColor.withValues(alpha: 0.35),
          width: selected ? 2.2 : 1.4,
        ),
      ),
      child: ClipOval(
        child: character.idleAsset != null
            ? Image.asset(
                character.idleAsset!,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.58),
                cacheWidth: (size * 2.5).round().clamp(96, 256),
              )
            : CustomPaint(
                painter: _AvatarHeadPainter(character),
              ),
      ),
    );
  }
}

class _AvatarHeadPainter extends CustomPainter {
  const _AvatarHeadPainter(this.character);

  final TobiCharacter character;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2);

    // Shoulders
    final shoulders = Path()
      ..moveTo(center.dx - s * 0.42, size.height)
      ..quadraticBezierTo(
        center.dx,
        center.dy + s * 0.14,
        center.dx + s * 0.42,
        size.height,
      )
      ..close();
    canvas.drawPath(shoulders, Paint()..color = character.primaryColor);

    // Head
    final headCenter = Offset(center.dx, center.dy - s * 0.04);
    canvas.drawCircle(
      headCenter,
      s * 0.25,
      Paint()..color = const Color(0xFFFFDFC4),
    );

    final style = character.visualStyle;
    if (style == CharacterVisualStyle.tobiHero) {
      canvas.drawArc(
        Rect.fromCircle(center: headCenter, radius: s * 0.26),
        math.pi * 0.95,
        math.pi * 1.1,
        true,
        Paint()..color = const Color(0xFF56BDB5),
      );
      canvas.drawArc(
        Rect.fromCircle(center: headCenter, radius: s * 0.24),
        0.15,
        math.pi - 0.3,
        true,
        Paint()..color = const Color(0xFFF3EBD4),
      );
    } else if (style == CharacterVisualStyle.nouraScholar ||
        style == CharacterVisualStyle.aishaStrategist) {
      canvas.drawArc(
        Rect.fromCircle(center: headCenter, radius: s * 0.29),
        math.pi * 0.85,
        math.pi * 1.3,
        false,
        Paint()
          ..color = character.primaryColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.11,
      );
    } else {
      canvas.drawArc(
        Rect.fromCircle(center: headCenter, radius: s * 0.26),
        math.pi,
        math.pi,
        true,
        Paint()..color = character.accentColor,
      );
    }

    // Eyes
    final eyePaint = Paint()..color = const Color(0xFF132231);
    canvas.drawCircle(
      Offset(headCenter.dx - s * 0.08, headCenter.dy),
      s * 0.034,
      eyePaint,
    );
    canvas.drawCircle(
      Offset(headCenter.dx + s * 0.08, headCenter.dy),
      s * 0.034,
      eyePaint,
    );
    if (style == CharacterVisualStyle.nouraScholar) {
      final glasses = Paint()
        ..color = const Color(0xFFFFC56E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.025;
      canvas.drawCircle(
        Offset(headCenter.dx - s * 0.08, headCenter.dy),
        s * 0.065,
        glasses,
      );
      canvas.drawCircle(
        Offset(headCenter.dx + s * 0.08, headCenter.dy),
        s * 0.065,
        glasses,
      );
    } else if (style == CharacterVisualStyle.kodaCyber ||
        style == CharacterVisualStyle.zaynBuddy) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: headCenter,
            width: s * 0.36,
            height: s * 0.11,
          ),
          Radius.circular(s * 0.04),
        ),
        Paint()..color = character.accentColor.withValues(alpha: 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarHeadPainter oldDelegate) =>
      oldDelegate.character.id != character.id;
}
