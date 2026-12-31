import 'package:flutter/material.dart';

import 'characters/articulated_character_painter.dart';
import 'characters/character_catalog.dart';
import 'characters/character_motion.dart';

class TobiCharacterIllustration extends StatelessWidget {
  const TobiCharacterIllustration({
    super.key,
    this.mood = CharacterMood.idle,
    this.questionContext,
    this.animate = true,
    this.preferPortrait4k = false,
    this.actionBurstToken = 0,
    this.animationSpeed = 1.0,
    this.onTap,
  });

  final CharacterMood mood;
  final String? questionContext;
  final bool animate;
  final bool preferPortrait4k;
  final int actionBurstToken;
  final double animationSpeed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'توبي، شخصية أنمي أصلية كاملة بقناع ورداء كحلي',
        child: ExcludeSemantics(
          child: ArticulatedCharacterView(
            character: defaultTobiCharacter,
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
