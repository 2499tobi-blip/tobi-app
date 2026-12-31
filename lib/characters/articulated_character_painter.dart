import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'character_catalog.dart';
import 'character_motion.dart';

/// Animated, 60fps 2.5D volumetric articulated human companion for any [TobiCharacter].
class ArticulatedCharacterView extends StatefulWidget {
  const ArticulatedCharacterView({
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
  State<ArticulatedCharacterView> createState() =>
      _ArticulatedCharacterViewState();
}

class _ArticulatedCharacterViewState extends State<ArticulatedCharacterView>
    with SingleTickerProviderStateMixin {
  late final CharacterPoseEngine _engine;
  late final ValueNotifier<CharacterPose> _poseNotifier;
  Ticker? _ticker;
  Duration _lastTimestamp = Duration.zero;

  @override
  void initState() {
    super.initState();
    _engine = CharacterPoseEngine(seed: widget.character.id.hashCode)
      ..setMood(widget.mood);
    if (widget.questionContext != null && widget.questionContext!.isNotEmpty) {
      _engine.setQuestionContext(widget.questionContext!);
    }
    _poseNotifier = ValueNotifier<CharacterPose>(_engine.step(0.016));
    if (widget.animate) {
      _startTicker();
    }
  }

  @override
  void didUpdateWidget(covariant ArticulatedCharacterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.questionContext != widget.questionContext &&
        widget.questionContext != null &&
        widget.questionContext!.isNotEmpty) {
      _engine.setQuestionContext(widget.questionContext!);
    }
    if (oldWidget.mood != widget.mood) {
      _engine.setMood(widget.mood);
    }
    if (oldWidget.actionBurstToken != widget.actionBurstToken) {
      _engine.triggerRandomAction();
    }
    if (oldWidget.animate != widget.animate) {
      if (widget.animate) {
        _startTicker();
      } else {
        _ticker?.stop();
        _ticker?.dispose();
        _ticker = null;
        _lastTimestamp = Duration.zero;
      }
    }
  }

  void _startTicker() {
    if (_ticker != null) return;
    _ticker = createTicker((elapsed) {
      final dt = _lastTimestamp == Duration.zero
          ? 0.016
          : (elapsed - _lastTimestamp).inMicroseconds / 1000000.0;
      _lastTimestamp = elapsed;
      if (!mounted) return;
      _poseNotifier.value = _engine.step(dt * widget.animationSpeed.clamp(0.5, 1.8));
    });
    _ticker!.start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _poseNotifier.dispose();
    super.dispose();
  }

  void _handleTap() {
    _engine.triggerRandomAction();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final usePhotoPortrait =
        widget.preferPortrait4k && widget.character.idleAsset != null;

    final stage = RepaintBoundary(
      child: usePhotoPortrait
          ? _Realistic4kCharacterStage(
              character: widget.character,
              poseListenable: _poseNotifier,
              mood: widget.mood,
            )
          : CustomPaint(
              painter: _ArticulatedCharacterPainter(
                character: widget.character,
                poseListenable: _poseNotifier,
                mood: widget.mood,
              ),
              child: const SizedBox.expand(),
            ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _handleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          stage,
          PositionedDirectional(
            top: 6,
            start: 8,
            child: IgnorePointer(
              child: ValueListenableBuilder<CharacterPose>(
                valueListenable: _poseNotifier,
                builder: (context, pose, _) {
                  final showHmmBubble = widget.mood == CharacterMood.thinking ||
                      (pose.activeAction == CharacterAction.hmmPonder &&
                          pose.hmmPulse > 0.2);
                  if (!showHmmBubble) return const SizedBox.shrink();
                  final bubbleText =
                      thinkingBubbleForElapsed(pose.thoughtPhase);
                  return Container(
                    constraints: const BoxConstraints(maxWidth: 168),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF152238).withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: widget.character.accentColor
                            .withValues(alpha: 0.65),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bubble_chart_rounded,
                          size: 14,
                          color: widget.character.accentColor,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            bubbleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFF8FAFC),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Realistic4kCharacterStage extends StatelessWidget {
  const _Realistic4kCharacterStage({
    required this.character,
    required this.poseListenable,
    required this.mood,
  });

  final TobiCharacter character;
  final ValueNotifier<CharacterPose> poseListenable;
  final CharacterMood mood;

  String _activeAssetFor(CharacterPose pose) {
    final idle = character.idleAsset!;
    switch (pose.activeAction) {
      case CharacterAction.scratchHead:
      case CharacterAction.thinkChin:
      case CharacterAction.hmmPonder:
        return character.scratchAsset ?? idle;
      case CharacterAction.explainHands:
      case CharacterAction.wave:
      case CharacterAction.happyBounce:
      case CharacterAction.eurekaPop:
      case CharacterAction.nodYes:
        return character.speakAsset ?? idle;
      case CharacterAction.lookLeftRight:
      case CharacterAction.dramaticSway:
      case CharacterAction.leanInListen:
        return character.lookAsset ?? idle;
      case CharacterAction.relaxed:
      case CharacterAction.shrugAdjust:
        if (mood == CharacterMood.speaking) {
          return character.speakAsset ?? idle;
        }
        if (mood == CharacterMood.thinking) {
          return character.scratchAsset ?? idle;
        }
        return idle;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSpeaking = mood == CharacterMood.speaking;
    final isThinking = mood == CharacterMood.thinking;
    final uniqueAssets = <String>{
      character.idleAsset!,
      if (character.scratchAsset != null) character.scratchAsset!,
      if (character.speakAsset != null) character.speakAsset!,
      if (character.lookAsset != null) character.lookAsset!,
    }.toList(growable: false);

    final maskedPortraits = RepaintBoundary(
      child: ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0.02, 0.14, 0.86, 0.98],
        ).createShader(bounds),
        blendMode: BlendMode.dstIn,
        child: ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0.02, 0.11, 0.78, 0.96],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: ValueListenableBuilder<CharacterPose>(
            valueListenable: poseListenable,
            builder: (context, pose, _) {
              final activeAsset = _activeAssetFor(pose);
              return Stack(
                fit: StackFit.expand,
                children: [
                  for (final asset in uniqueAssets)
                    AnimatedOpacity(
                      opacity: asset == activeAsset ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 100),
                      curve: Curves.easeOut,
                      child: Image.asset(
                        asset,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.35),
                        cacheWidth: 720,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );

    return Center(
      child: AspectRatio(
        aspectRatio: 0.84,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _StageMotionAuraPainter(
                  character: character,
                  poseListenable: poseListenable,
                  mood: mood,
                ),
              ),
            ),
            AnimatedBuilder(
              animation: poseListenable,
              child: maskedPortraits,
              builder: (context, child) {
                final pose = poseListenable.value;
                final speakBounce = isSpeaking ? -pose.mouthOpen * 5.0 : 0.0;
                final scale = pose.zoomScale +
                    (isSpeaking ? pose.mouthOpen * 0.022 : 0.0);
                final transform = Matrix4.identity()
                  ..setEntry(3, 2, 0.0014)
                  ..translateByDouble(
                    pose.torsoShiftX * 1.15,
                    pose.floatY * 0.9 + speakBounce,
                    0.0,
                    1.0,
                  )
                  ..rotateY(pose.headYaw * 0.42)
                  ..rotateX(pose.headPitch * 0.35)
                  ..rotateZ(pose.headTilt * 0.45)
                  ..scaleByDouble(scale, scale, 1.0, 1.0);
                return Transform(
                  alignment: Alignment.center,
                  transform: transform,
                  child: child,
                );
              },
            ),
            if (isSpeaking || isThinking)
              Positioned(
                left: 18,
                right: 18,
                bottom: 8,
                child: ValueListenableBuilder<CharacterPose>(
                  valueListenable: poseListenable,
                  builder: (context, pose, _) => Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      final wave =
                          math.sin(pose.thoughtPhase * 11.0 + index * 0.9);
                      final height = isSpeaking
                          ? 6.0 +
                              (wave + 1.0) * 6.0 * (0.4 + pose.speechPulse * 0.6)
                          : 5.0 + (wave + 1.0) * 3.0;
                      return Container(
                        width: 4,
                        height: height,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: character.primaryColor.withValues(alpha: 0.72),
                        ),
                      );
                    }),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StageMotionAuraPainter extends CustomPainter {
  _StageMotionAuraPainter({
    required this.character,
    required this.poseListenable,
    required this.mood,
  }) : super(repaint: poseListenable);

  final TobiCharacter character;
  final ValueNotifier<CharacterPose> poseListenable;
  final CharacterMood mood;

  CharacterPose get pose => poseListenable.value;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.48);
    final radius = size.shortestSide * 0.44;

    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          character.accentColor.withValues(
            alpha: mood == CharacterMood.speaking ? 0.22 : 0.12,
          ),
          character.primaryColor.withValues(alpha: 0.06),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 1.15));
    canvas.drawCircle(center, radius * 1.15, haloPaint);

    final ringPaint = Paint()
      ..color = character.primaryColor.withValues(
        alpha: mood == CharacterMood.speaking ? 0.28 : 0.14,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final spin = pose.thoughtPhase * 0.55;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * (0.96 + pose.breath * 0.04)),
      spin,
      1.3,
      false,
      ringPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * (0.96 + pose.breath * 0.04)),
      spin + math.pi,
      1.3,
      false,
      ringPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _StageMotionAuraPainter oldDelegate) =>
      oldDelegate.character.id != character.id || oldDelegate.mood != mood;
}

class _ArticulatedCharacterPainter extends CustomPainter {
  _ArticulatedCharacterPainter({
    required this.character,
    required this.poseListenable,
    required this.mood,
  }) : super(repaint: poseListenable);

  final TobiCharacter character;
  final ValueNotifier<CharacterPose> poseListenable;
  final CharacterMood mood;

  CharacterPose get pose => poseListenable.value;

  static const _ink = Color(0xFF1A2536);
  static const _gold = Color(0xFFF5B841);

  ({Color light, Color mid, Color shadow, Color contour}) get _skinTone {
    switch (character.visualStyle) {
      case CharacterVisualStyle.tobiHero:
        return (
          light: const Color(0xFFE7B690),
          mid: const Color(0xFFD1966E),
          shadow: const Color(0xFFA76A47),
          contour: const Color(0xFF7B482E),
        );
      case CharacterVisualStyle.nouraScholar:
      case CharacterVisualStyle.lulwaTutor:
        return (
          light: const Color(0xFFF3CEAF),
          mid: const Color(0xFFDEB08B),
          shadow: const Color(0xFFB8845E),
          contour: const Color(0xFF8A593A),
        );
      case CharacterVisualStyle.aishaStrategist:
        return (
          light: const Color(0xFFC88B63),
          mid: const Color(0xFFAC6D46),
          shadow: const Color(0xFF824B2B),
          contour: const Color(0xFF5D3119),
        );
      case CharacterVisualStyle.hakeemSage:
      case CharacterVisualStyle.zaynBuddy:
        return (
          light: const Color(0xFFDDA87E),
          mid: const Color(0xFFC1855A),
          shadow: const Color(0xFF945B38),
          contour: const Color(0xFF6B3C22),
        );
      case CharacterVisualStyle.kodaCyber:
      case CharacterVisualStyle.rawiStoryteller:
      case CharacterVisualStyle.customStar:
        return (
          light: const Color(0xFFF6D8BE),
          mid: const Color(0xFFE5BA98),
          shadow: const Color(0xFFC08E6B),
          contour: const Color(0xFF8F6043),
        );
    }
  }

  Color get _skinLight => _skinTone.light;
  Color get _skin => _skinTone.mid;
  Color get _skinShadow => _skinTone.shadow;
  Color get _skinContour => _skinTone.contour;

  @override
  void paint(Canvas canvas, Size size) {
    const designSize = Size(400, 620);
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
    _drawGroundShadow(canvas);

    // Floating human character root
    canvas
      ..save()
      ..translate(0, pose.floatY);

    _drawBackCapeOrRobe(canvas);
    _drawLegsAndBoots(canvas);

    // Upper body pivot at waist (200, 410)
    canvas
      ..save()
      ..translate(200 + pose.torsoShiftX, 410)
      ..rotate(pose.torsoLean)
      ..scale(1.0 + pose.breath * 0.014, 1.0 + pose.breath * 0.018)
      ..translate(-200, -410);

    final shoulderLift =
        pose.activeAction == CharacterAction.shrugAdjust ? -8.0 : 0.0;
    final leftShoulder = Offset(142, 232 + shoulderLift);
    final rightShoulder = Offset(258, 232 + shoulderLift);

    final yawShift = pose.headYaw * 14.0;
    final headOrigin = Offset(200, 206 + pose.headNod);
    Offset transformHeadPoint(Offset localPoint) {
      final delta = localPoint - headOrigin;
      final cosT = math.cos(pose.headTilt);
      final sinT = math.sin(pose.headTilt);
      return headOrigin +
          Offset(
            delta.dx * cosT - delta.dy * sinT,
            delta.dx * sinT + delta.dy * cosT,
          );
    }

    final templeTarget = transformHeadPoint(
      Offset(238 + yawShift * 0.55 + math.sin(pose.thoughtPhase * 12.0) * 6.5, 86),
    );
    final chinTarget = transformHeadPoint(
      Offset(
        204 + yawShift * 0.72,
        198 + math.sin(pose.thoughtPhase * 6.0) * 2.5,
      ),
    );

    final targets = _computeArmTargets(
      leftShoulder: leftShoulder,
      rightShoulder: rightShoulder,
      templeTarget: templeTarget,
      chinTarget: chinTarget,
    );

    final rightArmRaised = pose.rightHandPose != HandPose.relaxed;
    final leftArmRaised = pose.leftHandPose != HandPose.relaxed;

    if (!leftArmRaised) {
      _drawIKArm(
        canvas,
        shoulder: leftShoulder,
        targetWrist: targets.leftWrist,
        handPose: pose.leftHandPose,
        isLeft: true,
        overhead: targets.leftOverhead,
      );
    }
    if (!rightArmRaised) {
      _drawIKArm(
        canvas,
        shoulder: rightShoulder,
        targetWrist: targets.rightWrist,
        handPose: pose.rightHandPose,
        isLeft: false,
        overhead: targets.rightOverhead,
      );
    }

    _drawTorsoAndCostume(canvas);

    // Articulated head with 3D yaw, tilt, nod & detailed features
    _drawArticulatedHead(canvas);

    // Foreground gesturing / scratching / waving arms in front of torso/head
    if (leftArmRaised) {
      _drawIKArm(
        canvas,
        shoulder: leftShoulder,
        targetWrist: targets.leftWrist,
        handPose: pose.leftHandPose,
        isLeft: true,
        overhead: targets.leftOverhead,
      );
    }
    if (rightArmRaised) {
      _drawIKArm(
        canvas,
        shoulder: rightShoulder,
        targetWrist: targets.rightWrist,
        handPose: pose.rightHandPose,
        isLeft: false,
        overhead: targets.rightOverhead,
      );
    }

    canvas.restore(); // torso
    canvas.restore(); // floatY

    if (mood == CharacterMood.thinking ||
        pose.activeAction == CharacterAction.hmmPonder ||
        pose.activeAction == CharacterAction.thinkChin) {
      _drawThinkingOrbs(canvas);
    }

    canvas.restore(); // root scale
  }

  ({
    Offset leftWrist,
    Offset rightWrist,
    bool leftOverhead,
    bool rightOverhead,
  }) _computeArmTargets({
    required Offset leftShoulder,
    required Offset rightShoulder,
    required Offset templeTarget,
    required Offset chinTarget,
  }) {
    final t = pose.thoughtPhase;
    final speaking = mood == CharacterMood.speaking;
    final gestureScale = speaking ? 1.15 : 0.92;
    final beatA = math.sin(t * 5.2) * gestureScale;
    final beatB = math.cos(t * 4.4) * gestureScale;

    Offset leftWrist;
    Offset rightWrist;
    var leftOverhead = false;
    var rightOverhead = false;

    if (pose.rightHandPose == HandPose.scratch) {
      rightWrist = templeTarget;
      rightOverhead = true;
    } else if (pose.rightHandPose == HandPose.chinTouch) {
      rightWrist = chinTarget;
    } else if (pose.rightHandPose == HandPose.wave) {
      rightWrist = Offset(
        296 + math.sin(t * 9.5) * 20,
        134 + math.cos(t * 9.5).abs() * 10,
      );
      rightOverhead = true;
    } else if (pose.rightHandPose == HandPose.point) {
      rightWrist = Offset(
        262 - beatB * 18,
        244 - beatA.abs() * 26,
      );
    } else if (pose.rightHandPose == HandPose.openPalm) {
      if (pose.activeAction == CharacterAction.shrugAdjust) {
        rightWrist = Offset(292, 266 - (pose.floatY.abs() * 1.4));
      } else {
        rightWrist = Offset(
          264 - beatA * 22,
          286 - beatB * 28,
        );
      }
    } else {
      rightWrist = Offset(
        rightShoulder.dx + 14 + math.sin(t * 2.0) * 6,
        368 + math.cos(t * 2.0) * 4,
      );
    }

    if (pose.leftHandPose == HandPose.wave) {
      leftWrist = Offset(
        104 + math.sin(t * 7.5) * 16,
        168 + math.cos(t * 7.5).abs() * 12,
      );
      leftOverhead = true;
    } else if (pose.rightHandPose == HandPose.chinTouch) {
      // Folded left arm subtly supporting the thinking right elbow
      leftWrist = Offset(214, 296 + math.sin(t * 2.2) * 3);
    } else if (pose.leftHandPose == HandPose.point) {
      leftWrist = Offset(
        138 + beatA * 18,
        244 - beatB.abs() * 26,
      );
    } else if (pose.leftHandPose == HandPose.openPalm) {
      if (pose.activeAction == CharacterAction.shrugAdjust) {
        leftWrist = Offset(108, 266 - (pose.floatY.abs() * 1.4));
      } else {
        leftWrist = Offset(
          136 + beatB * 22,
          286 - beatA * 28,
        );
      }
    } else {
      leftWrist = Offset(
        leftShoulder.dx - 14 - math.sin(t * 2.0) * 6,
        368 + math.sin(t * 2.0) * 4,
      );
    }

    return (
      leftWrist: leftWrist,
      rightWrist: rightWrist,
      leftOverhead: leftOverhead,
      rightOverhead: rightOverhead,
    );
  }

  void _drawIKArm(
    Canvas canvas, {
    required Offset shoulder,
    required Offset targetWrist,
    required HandPose handPose,
    required bool isLeft,
    required bool overhead,
  }) {
    const upperLen = 84.0;
    const foreLen = 82.0;

    final delta = targetWrist - shoulder;
    final rawDist = delta.distance;
    // Slight 2.5D foreshortening when hands lift forward toward chin/chest
    final foreshorten = overhead ? 1.0 : (rawDist < 115 ? 0.84 : 0.96);
    final l1 = upperLen * foreshorten;
    final l2 = foreLen * foreshorten;

    final dist = rawDist.clamp((l1 - l2).abs() + 4.0, l1 + l2 - 1.5);
    final wrist = rawDist > dist
        ? shoulder + delta * (dist / rawDist)
        : targetWrist;

    final angleToWrist = math.atan2(wrist.dy - shoulder.dy, wrist.dx - shoulder.dx);
    final cosElbow =
        ((dist * dist + l1 * l1 - l2 * l2) / (2 * dist * l1)).clamp(-1.0, 1.0);
    final bendAngle = math.acos(cosElbow);

    final elbowPlus = shoulder +
        Offset(
          math.cos(angleToWrist + bendAngle) * l1,
          math.sin(angleToWrist + bendAngle) * l1,
        );
    final elbowMinus = shoulder +
        Offset(
          math.cos(angleToWrist - bendAngle) * l1,
          math.sin(angleToWrist - bendAngle) * l1,
        );

    // Choose the anatomical outward elbow solution (out away from spine & lower when chest height)
    double score(Offset candidate) {
      final outward = isLeft ? (200 - candidate.dx) : (candidate.dx - 200);
      final downward = overhead ? 0.0 : candidate.dy * 0.45;
      return outward + downward;
    }

    final elbow = score(elbowPlus) >= score(elbowMinus) ? elbowPlus : elbowMinus;
    final armVec = wrist - elbow;
    final totalAngle = math.atan2(armVec.dx == 0 && armVec.dy == 0 ? 1 : -armVec.dx, armVec.dy);

    final isTobi = character.visualStyle == CharacterVisualStyle.tobiHero;
    final sleeveLight = isTobi
        ? const Color(0xFF3E5E76)
        : Color.lerp(character.primaryColor, Colors.white, 0.22)!;
    final sleeveDark = isTobi
        ? const Color(0xFF192E42)
        : Color.lerp(character.primaryColor, _ink, 0.48)!;
    final sleeveEdge = Color.lerp(sleeveDark, _ink, 0.45)!.withValues(alpha: 0.65);

    final upperPath = _buildLimbSegmentPath(
      start: shoulder,
      end: elbow,
      startRadius: 15.5,
      endRadius: 12.5,
    );
    final forePath = _buildLimbSegmentPath(
      start: elbow,
      end: wrist,
      startRadius: 12.5,
      endRadius: 10.0,
    );
    final outlinePaint = Paint()
      ..color = sleeveEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(upperPath, outlinePaint);
    canvas.drawPath(forePath, outlinePaint);

    canvas.drawPath(
      upperPath,
      Paint()
        ..shader = LinearGradient(
          colors: [sleeveLight, sleeveDark],
        ).createShader(upperPath.getBounds()),
    );

    // Subtle shoulder cuff trim
    canvas.drawCircle(
      shoulder,
      8.5,
      Paint()..color = sleeveDark.withValues(alpha: 0.72),
    );
    canvas.drawCircle(
      shoulder,
      5.5,
      Paint()
        ..color = (isTobi ? _gold : character.accentColor).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.drawPath(
      forePath,
      Paint()
        ..shader = LinearGradient(
          colors: [sleeveLight, sleeveDark],
        ).createShader(forePath.getBounds()),
    );

    // Embroidered sleeve cuff ring
    final cuffDir = Offset(
      -math.sin(totalAngle + math.pi / 2),
      math.cos(totalAngle + math.pi / 2),
    );
    canvas.drawLine(
      wrist - cuffDir * 9.5,
      wrist + cuffDir * 9.5,
      Paint()
        ..color = (isTobi ? _gold : character.accentColor).withValues(alpha: 0.9)
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    _drawArticulatedHand(
      canvas,
      wrist: wrist,
      armAngle: totalAngle,
      handPose: handPose,
      isLeft: isLeft,
      isGloved: false,
    );
  }

  void _drawAtmosphere(Canvas canvas) {
    final p = character.primaryColor;
    final a = character.accentColor;

    final halo = Paint()
      ..shader = RadialGradient(
        colors: [
          a.withValues(alpha: mood == CharacterMood.speaking ? 0.34 : 0.22),
          p.withValues(alpha: 0.16),
          p.withValues(alpha: 0.0),
        ],
      ).createShader(const Rect.fromLTWH(20, 15, 360, 565));
    canvas.drawOval(const Rect.fromLTWH(20, 15, 360, 565), halo);

    final ringPaint = Paint()
      ..color = a.withValues(alpha: mood == CharacterMood.speaking ? 0.42 : 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final drift = pose.breath * 0.08;
    canvas.drawArc(
      const Rect.fromLTWH(38, 52, 324, 430),
      -2.45 + drift,
      1.15,
      false,
      ringPaint,
    );
    canvas.drawArc(
      const Rect.fromLTWH(38, 52, 324, 430),
      0.45 - drift,
      1.15,
      false,
      ringPaint,
    );

    if (mood == CharacterMood.speaking) {
      final wavePaint = Paint()
        ..color = a.withValues(alpha: 0.28 + pose.speechPulse * 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2;
      final radius = 155 + pose.speechPulse * 14;
      canvas.drawCircle(const Offset(200, 260), radius, wavePaint);
    }

    _star(canvas, Offset(60, 155 + pose.floatY * 0.4), 8, a.withValues(alpha: 0.85));
    _star(canvas, Offset(342, 205 - pose.floatY * 0.4), 7, p.withValues(alpha: 0.85));
    _star(canvas, const Offset(68, 376), 5.5, _gold.withValues(alpha: 0.78));
    _star(canvas, const Offset(334, 428), 6.5, a.withValues(alpha: 0.8));
  }

  void _drawGroundShadow(Canvas canvas) {
    final shadowWidth = 152 - pose.floatY * 1.4;
    final glowFloor = Paint()
      ..shader = RadialGradient(
        colors: [
          character.accentColor.withValues(alpha: 0.32),
          character.primaryColor.withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCenter(center: const Offset(200, 594), width: shadowWidth * 1.35, height: 34),
      );
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(200, 594),
        width: shadowWidth * 1.35,
        height: 30,
      ),
      glowFloor,
    );
    final groundShadow = Paint()
      ..color = const Color(0x88040812)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(200, 594),
        width: shadowWidth,
        height: 16,
      ),
      groundShadow,
    );
  }

  void _drawBackCapeOrRobe(Canvas canvas) {
    final sway = pose.capeSway;
    final style = character.visualStyle;
    final isTobi = style == CharacterVisualStyle.tobiHero;
    final dark = isTobi
        ? const Color(0xFF172B3D)
        : Color.lerp(character.primaryColor, const Color(0xFF0E1726), 0.55)!;
    final mid = isTobi
        ? const Color(0xFF253E53)
        : character.primaryColor;
    final light = isTobi
        ? const Color(0xFF35566B)
        : Color.lerp(character.primaryColor, Colors.white, 0.22)!;

    final cape = Path()
      ..moveTo(142 + pose.torsoShiftX * 0.6, 204)
      ..cubicTo(
        112,
        220,
        92 + sway * 0.4,
        305,
        62 + sway,
        476,
      )
      ..cubicTo(
        86 + sway,
        498,
        114 + sway * 0.7,
        504,
        142 + sway * 0.5,
        472,
      )
      ..lineTo(200 + sway * 0.4, 514)
      ..lineTo(258 + sway * 0.5, 472)
      ..cubicTo(
        286 + sway * 0.7,
        504,
        314 + sway,
        498,
        338 + sway,
        476,
      )
      ..cubicTo(
        308 + sway * 0.4,
        305,
        288,
        220,
        258 + pose.torsoShiftX * 0.6,
        204,
      )
      ..close();

    canvas.drawShadow(cape, dark.withValues(alpha: 0.4), 14, true);
    _fill(
      canvas,
      cape,
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [light, mid, dark],
      ),
      outline: _ink,
      strokeWidth: 3.4,
    );

    // Inner cloak folds & lining
    canvas
      ..save()
      ..clipPath(cape);
    final foldPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final folds = Path()
      ..moveTo(116, 265)
      ..cubicTo(102 + sway * 0.4, 340, 96 + sway * 0.7, 410, 82 + sway, 472)
      ..moveTo(284, 265)
      ..cubicTo(298 + sway * 0.4, 340, 304 + sway * 0.7, 410, 318 + sway, 472);
    canvas.drawPath(folds, foldPaint);

    final trimPaint = Paint()
      ..color = (isTobi ? const Color(0xFF7FD1C6) : character.accentColor)
          .withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawLine(
      Offset(74 + sway, 472),
      Offset(142 + sway * 0.5, 468),
      trimPaint,
    );
    canvas.drawLine(
      Offset(258 + sway * 0.5, 468),
      Offset(326 + sway, 472),
      trimPaint,
    );
    canvas.restore();
  }

  void _drawLegsAndBoots(Canvas canvas) {
    final shift = pose.torsoShiftX * 0.35;
    final pantLight = character.visualStyle == CharacterVisualStyle.tobiHero
        ? const Color(0xFF354D62)
        : Color.lerp(character.primaryColor, const Color(0xFF283747), 0.65)!;
    final pantDark = const Color(0xFF172636);

    final leftLeg = Path()
      ..moveTo(160 + shift, 405)
      ..cubicTo(156 + shift, 444, 152, 488, 154, 540)
      ..lineTo(192, 544)
      ..cubicTo(198, 498, 198 + shift, 452, 198 + shift, 414)
      ..close();
    final rightLeg = Path()
      ..moveTo(202 + shift, 414)
      ..cubicTo(202 + shift, 452, 202, 498, 208, 544)
      ..lineTo(246, 540)
      ..cubicTo(248, 488, 244 + shift, 444, 240 + shift, 405)
      ..close();

    _fill(
      canvas,
      leftLeg,
      LinearGradient(colors: [pantLight, pantDark]),
      outline: _ink,
      strokeWidth: 2.8,
    );
    _fill(
      canvas,
      rightLeg,
      LinearGradient(colors: [pantLight, pantDark]),
      outline: _ink,
      strokeWidth: 2.8,
    );

    // Knee guards / seams
    final seam = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawLine(const Offset(174, 428), const Offset(171, 520), seam);
    canvas.drawLine(const Offset(226, 428), const Offset(229, 520), seam);

    _drawDetailedBoot(canvas, const Rect.fromLTRB(144, 526, 196, 590), false);
    _drawDetailedBoot(canvas, const Rect.fromLTRB(204, 526, 256, 590), true);
  }

  void _drawDetailedBoot(Canvas canvas, Rect rect, bool mirrored) {
    final trim = character.visualStyle == CharacterVisualStyle.tobiHero
        ? _gold
        : character.accentColor;
    final boot = Path()
      ..moveTo(rect.left + 12, rect.top)
      ..lineTo(rect.right - 11, rect.top)
      ..lineTo(rect.right - 10, rect.bottom - 18)
      ..cubicTo(
        rect.right + 5,
        rect.bottom - 10,
        rect.right + 2,
        rect.bottom,
        rect.right - 12,
        rect.bottom,
      )
      ..lineTo(rect.left + 10, rect.bottom)
      ..cubicTo(
        rect.left - 2,
        rect.bottom - 2,
        rect.left + 2,
        rect.bottom - 14,
        rect.left + 12,
        rect.bottom - 18,
      )
      ..close();
    _fill(
      canvas,
      boot,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF425468), Color(0xFF172738)],
      ),
      outline: _ink,
      strokeWidth: 2.8,
    );

    final cuff = RRect.fromRectAndRadius(
      Rect.fromLTRB(rect.left + 8, rect.top + 5, rect.right - 8, rect.top + 19),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      cuff,
      Paint()
        ..color = character.primaryColor.withValues(alpha: 0.72),
    );
    canvas.drawRRect(
      cuff,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(
      Offset(mirrored ? rect.right - 17 : rect.left + 17, rect.top + 12),
      3.2,
      Paint()..color = trim,
    );
    canvas.drawLine(
      Offset(rect.left + 8, rect.bottom - 6),
      Offset(rect.right - 8, rect.bottom - 6),
      Paint()
        ..color = const Color(0xFF0E1822)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawTorsoAndCostume(Canvas canvas) {
    final isTobi = character.visualStyle == CharacterVisualStyle.tobiHero;
    final p = character.primaryColor;
    final a = character.accentColor;
    final topColor = isTobi
        ? const Color(0xFF557084)
        : Color.lerp(p, Colors.white, 0.22)!;
    final midColor = isTobi ? const Color(0xFF324B61) : p;
    final deepColor = isTobi
        ? const Color(0xFF1A3044)
        : Color.lerp(p, const Color(0xFF0F1926), 0.5)!;

    // Neck
    final neck = RRect.fromRectAndRadius(
      const Rect.fromLTRB(188, 195, 212, 224),
      const Radius.circular(8),
    );
    canvas.drawRRect(neck, Paint()..color = _skinShadow);

    // Main tunic / jacket
    final tunic = Path()
      ..moveTo(154, 218)
      ..cubicTo(166, 206, 182, 204, 200, 204)
      ..cubicTo(218, 204, 234, 206, 246, 218)
      ..lineTo(262, 266)
      ..lineTo(248, 294)
      ..lineTo(242, 412)
      ..cubicTo(216, 428, 184, 428, 158, 412)
      ..lineTo(152, 294)
      ..lineTo(138, 266)
      ..close();
    _fill(
      canvas,
      tunic,
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [topColor, midColor, deepColor],
      ),
      outline: _ink,
      strokeWidth: 3.2,
    );

    // Lapels / Shawl / Collar
    final lapelLeft = Path()
      ..moveTo(152, 218)
      ..lineTo(200, 258)
      ..lineTo(182, 286)
      ..lineTo(148, 258)
      ..close();
    final lapelRight = Path()
      ..moveTo(248, 218)
      ..lineTo(200, 258)
      ..lineTo(218, 286)
      ..lineTo(252, 258)
      ..close();
    _fill(
      canvas,
      lapelLeft,
      LinearGradient(colors: [midColor, deepColor]),
      outline: _ink,
      strokeWidth: 2,
    );
    _fill(
      canvas,
      lapelRight,
      LinearGradient(colors: [midColor, deepColor]),
      outline: _ink,
      strokeWidth: 2,
    );

    // Inner collar / tie / scarf accent
    final collar = Path()
      ..moveTo(162, 212)
      ..lineTo(200, 250)
      ..lineTo(238, 212)
      ..lineTo(222, 274)
      ..lineTo(200, 292)
      ..lineTo(178, 274)
      ..close();
    _fill(
      canvas,
      collar,
      LinearGradient(
        colors: isTobi
            ? const [Color(0xFF182F42), Color(0xFF314D60)]
            : [a, Color.lerp(a, deepColor, 0.38)!],
      ),
      outline: _ink,
      strokeWidth: 2.2,
    );

    // Costume emblem / buttons / tech lines
    _drawChestCrest(canvas, const Offset(200, 274), 10, isTobi ? _gold : a);

    final buttonPaint = Paint()..color = isTobi ? _gold : a;
    for (final y in const [314.0, 342.0, 370.0]) {
      canvas.drawCircle(Offset(178, y), 3.1, buttonPaint);
      canvas.drawCircle(Offset(222, y), 3.1, buttonPaint);
    }

    // Belt & buckle & pouches
    final belt = RRect.fromRectAndRadius(
      const Rect.fromLTRB(154, 392, 246, 420),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      belt,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF6B534C), Color(0xFF3E3538)],
        ).createShader(const Rect.fromLTRB(154, 392, 246, 420)),
    );
    canvas.drawRRect(
      belt,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final buckle = RRect.fromRectAndRadius(
      const Rect.fromLTRB(188, 395, 212, 417),
      const Radius.circular(4),
    );
    canvas.drawRRect(buckle, Paint()..color = isTobi ? _gold : a);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(193, 400, 207, 412),
        const Radius.circular(2),
      ),
      Paint()
        ..color = isTobi ? const Color(0xFF56BDB5) : deepColor,
    );

    if (isTobi) {
      _drawPouch(canvas, const Rect.fromLTRB(138, 386, 162, 422));
      _drawPouch(canvas, const Rect.fromLTRB(238, 386, 262, 422));
    }
  }

  void _drawPouch(Canvas canvas, Rect rect) {
    final pouch = RRect.fromRectAndRadius(rect, const Radius.circular(5));
    canvas.drawRRect(pouch, Paint()..color = const Color(0xFF33495D));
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
  }

  void _drawChestCrest(
    Canvas canvas,
    Offset center,
    double radius,
    Color gemColor,
  ) {
    final diamond = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * 0.72, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * 0.72, center.dy)
      ..close();
    _fill(
      canvas,
      diamond,
      LinearGradient(colors: [Colors.white, gemColor]),
      outline: _ink,
      strokeWidth: 1.5,
    );
  }



  Path _buildLimbSegmentPath({
    required Offset start,
    required Offset end,
    required double startRadius,
    required double endRadius,
  }) {
    final delta = end - start;
    final len = delta.distance;
    if (len < 0.001) return Path();
    final perp = Offset(-delta.dy / len, delta.dx / len);

    return Path()
      ..moveTo(start.dx + perp.dx * startRadius, start.dy + perp.dy * startRadius)
      ..lineTo(end.dx + perp.dx * endRadius, end.dy + perp.dy * endRadius)
      ..arcToPoint(
        Offset(end.dx - perp.dx * endRadius, end.dy - perp.dy * endRadius),
        radius: Radius.circular(endRadius),
        clockwise: false,
      )
      ..lineTo(start.dx - perp.dx * startRadius, start.dy - perp.dy * startRadius)
      ..arcToPoint(
        Offset(start.dx + perp.dx * startRadius, start.dy + perp.dy * startRadius),
        radius: Radius.circular(startRadius),
        clockwise: false,
      )
      ..close();
  }

  void _drawArticulatedHand(
    Canvas canvas, {
    required Offset wrist,
    required double armAngle,
    required HandPose handPose,
    required bool isLeft,
    required bool isGloved,
  }) {
    final handLight = isGloved ? const Color(0xFFFFE5CA) : _skinLight;
    final handMid = isGloved ? const Color(0xFFE7BA99) : _skin;
    final handDark = isGloved ? const Color(0xFFD8A68E) : _skinShadow;
    final handOutline = _skinContour.withValues(alpha: 0.72);

    canvas
      ..save()
      ..translate(wrist.dx, wrist.dy)
      ..rotate(armAngle);

    // Palm with soft 2.5D shading
    final palm = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-9.5, -2, 9.5, 14.5),
      const Radius.circular(6.5),
    );
    canvas.drawRRect(
      palm,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [handLight, handMid, handDark],
        ).createShader(const Rect.fromLTRB(-9.5, -2, 9.5, 14.5)),
    );
    canvas.drawRRect(
      palm,
      Paint()
        ..color = handOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final fingerPaint = Paint()
      ..color = handLight
      ..strokeWidth = 3.7
      ..strokeCap = StrokeCap.round;
    final fingerOutline = Paint()
      ..color = handOutline
      ..strokeWidth = 4.9
      ..strokeCap = StrokeCap.round;

    void drawFinger(Offset a, Offset b) {
      canvas.drawLine(a, b, fingerOutline);
      canvas.drawLine(a, b, fingerPaint);
    }

    final thumbX = isLeft ? 9.0 : -9.0;
    switch (handPose) {
      case HandPose.relaxed:
        drawFinger(Offset(thumbX, 4), Offset(thumbX * 1.25, 11));
        drawFinger(const Offset(-5, 13), const Offset(-4, 21));
        drawFinger(const Offset(0, 14), const Offset(0, 22));
        drawFinger(const Offset(5, 13), const Offset(4, 20));
      case HandPose.openPalm:
      case HandPose.wave:
        drawFinger(Offset(thumbX, 3), Offset(thumbX * 1.55, 9));
        drawFinger(const Offset(-6, 12), const Offset(-9, 23));
        drawFinger(const Offset(-2, 13), const Offset(-2, 25));
        drawFinger(const Offset(2, 13), const Offset(3, 24));
        drawFinger(const Offset(6, 12), const Offset(9, 21));
      case HandPose.point:
        drawFinger(Offset(thumbX, 3), Offset(thumbX * 1.3, 10));
        drawFinger(const Offset(-2, 13), const Offset(-2, 26));
        drawFinger(const Offset(3, 13), const Offset(3, 19));
      case HandPose.scratch:
        // Curled scratching fingertips
        drawFinger(const Offset(-5, 12), const Offset(-6, 22));
        drawFinger(const Offset(0, 13), const Offset(0, 24));
        drawFinger(const Offset(5, 12), const Offset(6, 21));
      case HandPose.chinTouch:
        drawFinger(Offset(thumbX, 3), Offset(thumbX * 1.3, 10));
        drawFinger(const Offset(-2, 13), const Offset(-1, 24));
        drawFinger(const Offset(3, 13), const Offset(4, 22));
    }

    canvas.restore();
  }

  void _drawArticulatedHead(Canvas canvas) {
    final style = character.visualStyle;
    final p = character.primaryColor;
    final a = character.accentColor;
    final yaw = pose.headYaw;
    final yawShift = yaw * 13.0;
    final backShift = -yaw * 5.0;

    canvas
      ..save()
      ..translate(200, 206 + pose.headNod)
      ..rotate(pose.headTilt)
      ..translate(-200, -206);

    // Back hood / back hair layer (moves opposite to yaw for 3D depth)
    if (style == CharacterVisualStyle.tobiHero) {
      _drawTobiHood(canvas, backShift);
    } else if (style == CharacterVisualStyle.nouraScholar ||
        style == CharacterVisualStyle.aishaStrategist) {
      _drawHijabBack(canvas, backShift, p);
    }

    // Ears with 3D yaw foreshortening
    final leftEarScale = (1.0 + yaw * 0.25).clamp(0.55, 1.25);
    final rightEarScale = (1.0 - yaw * 0.25).clamp(0.55, 1.25);
    _drawEar(canvas, Offset(148 + yawShift * 0.35, 136), leftEarScale);
    _drawEar(canvas, Offset(252 + yawShift * 0.35, 136), rightEarScale);

    // Face contour
    final face = Path()
      ..moveTo(153 + yawShift * 0.25, 84)
      ..cubicTo(
        162 + yawShift * 0.3,
        60,
        180 + yawShift * 0.4,
        52,
        200 + yawShift * 0.4,
        52,
      )
      ..cubicTo(
        220 + yawShift * 0.4,
        52,
        238 + yawShift * 0.3,
        60,
        247 + yawShift * 0.25,
        84,
      )
      ..lineTo(242 + yawShift * 0.25, 158)
      ..cubicTo(
        236 + yawShift * 0.4,
        188,
        220 + yawShift * 0.5,
        205,
        200 + yawShift * 0.5,
        208,
      )
      ..cubicTo(
        180 + yawShift * 0.5,
        205,
        164 + yawShift * 0.4,
        188,
        158 + yawShift * 0.25,
        158,
      )
      ..close();
    canvas.drawShadow(face, const Color(0x441B2738), 10, false);
    _fill(
      canvas,
      face,
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_skinLight, _skin, _skinShadow],
      ),
      outline: _skinContour.withValues(alpha: 0.58),
      strokeWidth: 1.5,
    );

    // Subtle facial volumetric highlight on forehead & cheekbones
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(200 + yawShift * 0.5, 92),
        width: 44,
        height: 22,
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Cheek warmth
    final blushColor = a.withValues(alpha: 0.17);
    final blush = Paint()
      ..color = blushColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(172 + yawShift * 0.85, 154),
        width: 22,
        height: 13,
      ),
      blush,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(228 + yawShift * 0.85, 154),
        width: 22,
        height: 13,
      ),
      blush,
    );

    // Eyes with 3D yaw perspective, blink, and gaze
    final leftEyeWidthScale = (1.0 - math.max(0.0, -yaw) * 0.16).clamp(0.78, 1.05);
    final rightEyeWidthScale = (1.0 - math.max(0.0, yaw) * 0.16).clamp(0.78, 1.05);
    final irisColor = style == CharacterVisualStyle.tobiHero
        ? const Color(0xFF4C8E82)
        : style == CharacterVisualStyle.hakeemSage
            ? const Color(0xFF475569)
            : Color.lerp(p, const Color(0xFF3E2723), 0.55)!;
    _drawExpressiveEye(
      canvas,
      Offset(180 + yawShift * 0.95, 128),
      irisColor: irisColor,
      widthScale: leftEyeWidthScale,
      mirrored: false,
    );
    _drawExpressiveEye(
      canvas,
      Offset(220 + yawShift * 0.95, 128),
      irisColor: irisColor,
      widthScale: rightEyeWidthScale,
      mirrored: true,
    );

    // Expressive Curved Eyebrows (arc up smoothly or furrow during "Mmm...")
    final browOffset = -pose.browRaise * 3.8;
    final innerSlope = pose.browRaise < -0.15 ? 2.4 : -1.4;
    final browColor = style == CharacterVisualStyle.hakeemSage
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF281D18);
    final browPaint = Paint()
      ..color = browColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    final leftBrow = Path()
      ..moveTo(164 + yawShift * 0.95, 111 + browOffset)
      ..quadraticBezierTo(
        177 + yawShift * 0.95,
        106 + browOffset - 1.5,
        191 + yawShift * 0.95,
        109 + browOffset + innerSlope,
      );
    final rightBrow = Path()
      ..moveTo(209 + yawShift * 0.95, 109 + browOffset + innerSlope)
      ..quadraticBezierTo(
        223 + yawShift * 0.95,
        106 + browOffset - 1.5,
        236 + yawShift * 0.95,
        111 + browOffset,
      );
    canvas.drawPath(leftBrow, browPaint);
    canvas.drawPath(rightBrow, browPaint);

    // Natural shaded nose bridge & soft nostril hint
    canvas.drawLine(
      Offset(200 + yawShift * 1.1, 134),
      Offset(199 + yawShift * 1.16, 150),
      Paint()
        ..color = _skinShadow.withValues(alpha: 0.72)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(200 + yawShift * 1.16, 151),
        width: 11,
        height: 5,
      ),
      0.15,
      math.pi - 0.3,
      false,
      Paint()
        ..color = _skinContour.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    // Beard (for elder Hakeem & storyteller subtle stubble accent) + Expressive Mouth!
    if (style == CharacterVisualStyle.hakeemSage) {
      _drawHakeemBeard(canvas, yawShift);
    }
    _drawAnimatedMouth(canvas, Offset(200 + yawShift * 0.95, 170));
    if (style == CharacterVisualStyle.tobiHero) {
      _drawTobiTechCollar(canvas, yawShift);
    }

    // Front Hair / Hijab / Glasses / Visor / Beret (with subtle front parallax)
    _drawHeadwearAndHair(canvas, yawShift * 0.72);

    canvas.restore();
  }

  void _drawEar(Canvas canvas, Offset center, double widthScale) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(widthScale, 1.0)
      ..translate(-center.dx, -center.dy);
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 17, height: 32),
      Paint()..color = _skin,
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 9, height: 18),
      Paint()..color = _skinShadow,
    );
    canvas.restore();
  }

  void _drawExpressiveEye(
    Canvas canvas,
    Offset center, {
    required Color irisColor,
    required double widthScale,
    required bool mirrored,
  }) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(widthScale, 1.0)
      ..translate(-center.dx, -center.dy);

    final blink = pose.blink.clamp(0.0, 1.0);
    if (blink > 0.78) {
      // Closed expressive curved lash line
      final closed = Path()
        ..moveTo(center.dx - 14, center.dy + 1)
        ..quadraticBezierTo(
          center.dx,
          center.dy + 7,
          center.dx + 14,
          center.dy + 1,
        );
      canvas.drawPath(
        closed,
        Paint()
          ..color = _ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
      return;
    }

    final openness = 1.0 - blink * 0.75;
    final h = 13.0 * openness;
    final white = Path()
      ..moveTo(center.dx - 15, center.dy)
      ..quadraticBezierTo(center.dx, center.dy - h, center.dx + 15, center.dy)
      ..quadraticBezierTo(center.dx + 11, center.dy + h, center.dx, center.dy + h)
      ..quadraticBezierTo(center.dx - 11, center.dy + h, center.dx - 15, center.dy)
      ..close();
    canvas.drawPath(white, Paint()..color = const Color(0xFFFFFAF0));

    final gazeOffset = Offset(pose.eyeGazeX * 4.2, pose.eyeGazeY * 2.4);
    final irisCenter = center + gazeOffset;
    canvas
      ..save()
      ..clipPath(white);
    canvas.drawOval(
      Rect.fromCenter(center: irisCenter, width: 13, height: 17 * openness),
      Paint()..color = irisColor,
    );
    canvas.drawOval(
      Rect.fromCenter(center: irisCenter, width: 7, height: 11 * openness),
      Paint()..color = _ink,
    );
    canvas.drawCircle(
      Offset(irisCenter.dx + (mirrored ? -2.2 : 2.2), irisCenter.dy - 3.5),
      2.6,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(irisCenter.dx + (mirrored ? 3.5 : -3.5), irisCenter.dy + 2.8),
      1.2,
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
    canvas.restore();

    // Upper lash & outline
    final lash = Path()
      ..moveTo(center.dx - 15, center.dy)
      ..quadraticBezierTo(center.dx, center.dy - h, center.dx + 15, center.dy);
    canvas.drawPath(
      lash,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();
  }

  void _drawAnimatedMouth(Canvas canvas, Offset center) {
    final open = pose.mouthOpen;
    final hmm = pose.hmmPulse;
    final lipLineColor = Color.lerp(_skinContour, const Color(0xFF7D2E35), 0.55)!;

    if (open > 0.08) {
      final mouthHeight = 4.5 + open * 12.0;
      final mouthWidth = 14.0 + (1.0 - open * 0.22) * 5.0;
      final mouthRect = Rect.fromCenter(
        center: center.translate(0, open * 2.2),
        width: mouthWidth,
        height: mouthHeight,
      );
      canvas.drawOval(mouthRect, Paint()..color = const Color(0xFF6B222A));
      // Subtle upper tooth glint while talking
      if (open > 0.28) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: mouthRect.topCenter.translate(0, mouthHeight * 0.24),
              width: mouthWidth * 0.56,
              height: mouthHeight * 0.26,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = const Color(0xFFFCF7F2),
        );
      }
      canvas.drawOval(
        Rect.fromCenter(
          center: mouthRect.bottomCenter.translate(0, -2.5),
          width: mouthWidth * 0.55,
          height: mouthHeight * 0.34,
        ),
        Paint()..color = const Color(0xFFD96B70),
      );
      canvas.drawOval(
        mouthRect,
        Paint()
          ..color = lipLineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    } else if (hmm > 0.05 || mood == CharacterMood.thinking) {
      // Pursed, murmuring "Mmm... mm-mm-mm" lips!
      final shift = (pose.eyeGazeX * 2.2).clamp(-2.5, 2.5);
      final press = 1.6 + hmm * 3.2;
      final width = 10.5 - hmm * 2.2;
      canvas.drawOval(
        Rect.fromCenter(
          center: center.translate(shift, 1.0),
          width: width,
          height: press,
        ),
        Paint()..color = lipLineColor.withValues(alpha: 0.72),
      );
      canvas.drawLine(
        center.translate(-width * 0.65 + shift, 1.0),
        center.translate(width * 0.65 + shift, 0.5),
        Paint()
          ..color = lipLineColor
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    } else if (mood == CharacterMood.sad || mood == CharacterMood.annoyed) {
      // Hurt / sad downturned mouth + small teardrop shimmer on sad mood
      final frown = Path()
        ..moveTo(center.dx - 11, center.dy + 4.5)
        ..quadraticBezierTo(center.dx, center.dy - 5.5, center.dx + 11, center.dy + 4.5);
      canvas.drawPath(
        frown,
        Paint()
          ..color = lipLineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
      if (mood == CharacterMood.sad) {
        canvas.drawOval(
          Rect.fromCenter(center: center.translate(22, -26), width: 4.2, height: 6.5),
          Paint()..color = const Color(0xFF7DD3FC).withValues(alpha: 0.85),
        );
      }
    } else if (mood == CharacterMood.happy || mood == CharacterMood.loving) {
      // Radiant joyful grin + rosy cheeks
      final grin = Path()
        ..moveTo(center.dx - 14, center.dy - 2)
        ..quadraticBezierTo(center.dx, center.dy + 11, center.dx + 14, center.dy - 2);
      canvas.drawPath(
        grin,
        Paint()
          ..color = lipLineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
      final blushColor = mood == CharacterMood.loving
          ? const Color(0xFFFB7185).withValues(alpha: 0.38)
          : const Color(0xFFF472B6).withValues(alpha: 0.25);
      canvas.drawOval(Rect.fromCenter(center: center.translate(-26, -16), width: 14, height: 7), Paint()..color = blushColor);
      canvas.drawOval(Rect.fromCenter(center: center.translate(26, -16), width: 14, height: 7), Paint()..color = blushColor);
    } else {
      final smile = Path()
        ..moveTo(center.dx - 11, center.dy - 1)
        ..quadraticBezierTo(center.dx, center.dy + 7.5, center.dx + 11, center.dy - 1);
      canvas.drawPath(
        smile,
        Paint()
          ..color = lipLineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _drawTobiHood(Canvas canvas, double backShift) {
    final hood = Path()
      ..moveTo(148 + backShift * 0.4, 220)
      ..cubicTo(118 + backShift, 195, 108 + backShift, 152, 114 + backShift, 104)
      ..cubicTo(122 + backShift, 48, 154, 18, 200, 17)
      ..cubicTo(246, 18, 278 + backShift, 48, 286 + backShift, 104)
      ..cubicTo(292 + backShift, 152, 282 + backShift, 195, 252 + backShift * 0.4, 220)
      ..lineTo(234, 190)
      ..lineTo(166, 190)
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
      strokeWidth: 4.5,
    );

    final innerRim = Path()
      ..moveTo(148, 196)
      ..cubicTo(130, 162, 132, 106, 153, 68)
      ..cubicTo(165, 48, 182, 39, 200, 38)
      ..cubicTo(218, 39, 235, 48, 247, 68)
      ..cubicTo(268, 106, 270, 162, 252, 196);
    canvas.drawPath(
      innerRim,
      Paint()
        ..color = const Color(0xFF6CC4B9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );

    // Golden hood crest
    final crest = Path()
      ..moveTo(200, 36)
      ..lineTo(214, 53)
      ..lineTo(200, 72)
      ..lineTo(186, 53)
      ..close();
    _fill(
      canvas,
      crest,
      const LinearGradient(colors: [Color(0xFFFFD98A), Color(0xFFC68758)]),
      outline: const Color(0xFF775441),
      strokeWidth: 1.4,
    );
  }

  void _drawTobiTechCollar(Canvas canvas, double yawShift) {
    // Sleek open tech collar below chin so Tobi's expressive face & mouth move freely
    final s = yawShift * 0.6;
    final collar = Path()
      ..moveTo(164 + s, 194)
      ..quadraticBezierTo(200 + s, 214, 236 + s, 194)
      ..lineTo(240 + s, 212)
      ..quadraticBezierTo(200 + s, 228, 160 + s, 212)
      ..close();
    _fill(
      canvas,
      collar,
      const LinearGradient(
        colors: [Color(0xFF284257), Color(0xFF172B3D)],
      ),
      outline: const Color(0xFF4C8E82),
      strokeWidth: 1.8,
    );
    _star(
      canvas,
      Offset(200 + s, 212),
      5.5 + pose.mouthOpen * 2.2,
      pose.mouthOpen > 0.12 ? _gold : const Color(0xFF56BDB5),
    );
  }

  void _drawHijabBack(Canvas canvas, double backShift, Color color) {
    final dark = Color.lerp(color, _ink, 0.42)!;
    final drape = Path()
      ..moveTo(136 + backShift * 0.5, 126)
      ..cubicTo(132 + backShift, 54, 162, 26, 200, 26)
      ..cubicTo(238, 26, 268 + backShift, 54, 264 + backShift * 0.5, 126)
      ..cubicTo(268 + pose.hairSway * 0.5, 185, 256, 224, 224, 236)
      ..lineTo(176, 236)
      ..cubicTo(144, 224, 132 + pose.hairSway * 0.5, 185, 136 + backShift * 0.5, 126)
      ..close();
    _fill(
      canvas,
      drape,
      LinearGradient(colors: [color, dark]),
      outline: _ink,
      strokeWidth: 2.8,
    );
  }

  void _drawHakeemBeard(Canvas canvas, double yawShift) {
    final beard = Path()
      ..moveTo(168 + yawShift * 0.5, 174)
      ..quadraticBezierTo(200 + yawShift * 0.8, 238, 232 + yawShift * 0.5, 174)
      ..quadraticBezierTo(200 + yawShift * 0.8, 198, 168 + yawShift * 0.5, 174)
      ..close();
    _fill(
      canvas,
      beard,
      const LinearGradient(colors: [Color(0xFFF8FAFC), Color(0xFFCBD5E1)]),
      outline: _ink,
      strokeWidth: 2,
    );
  }

  void _drawHeadwearAndHair(Canvas canvas, double frontShift) {
    final style = character.visualStyle;
    final p = character.primaryColor;
    final a = character.accentColor;

    if (style == CharacterVisualStyle.nouraScholar ||
        style == CharacterVisualStyle.aishaStrategist) {
      // Framed inner scarf wrap + forehead crown
      final wrap = Path()
        ..moveTo(144 + frontShift * 0.5, 126)
        ..cubicTo(144 + frontShift * 0.4, 58, 170, 32, 200, 32)
        ..cubicTo(230, 32, 256 + frontShift * 0.4, 58, 256 + frontShift * 0.5, 126)
        ..lineTo(242 + frontShift * 0.4, 110)
        ..cubicTo(236, 70, 164, 70, 158 + frontShift * 0.4, 110)
        ..close();
      _fill(
        canvas,
        wrap,
        LinearGradient(colors: [Color.lerp(p, Colors.white, 0.25)!, p]),
        outline: _ink,
        strokeWidth: 2.6,
      );
      if (style == CharacterVisualStyle.nouraScholar) {
        final leftCenter = Offset(180 + frontShift * 1.15, 128);
        final rightCenter = Offset(220 + frontShift * 1.15, 128);
        final lensTint = Paint()..color = Colors.white.withValues(alpha: 0.24);
        canvas.drawCircle(leftCenter, 16.5, lensTint);
        canvas.drawCircle(rightCenter, 16.5, lensTint);
        final glasses = Paint()
          ..color = const Color(0xFFB45309)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8;
        canvas.drawCircle(leftCenter, 16.5, glasses);
        canvas.drawCircle(rightCenter, 16.5, glasses);
        canvas.drawLine(
          Offset(leftCenter.dx + 16.5, 128),
          Offset(rightCenter.dx - 16.5, 128),
          glasses,
        );
        final lensGlint = Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          leftCenter.translate(-9, -8),
          leftCenter.translate(-3, -11),
          lensGlint,
        );
        canvas.drawLine(
          rightCenter.translate(-9, -8),
          rightCenter.translate(-3, -11),
          lensGlint,
        );
      } else {
        _star(canvas, Offset(200 + frontShift, 64), 6.5, a);
      }
      return;
    }

    // Layered Anime Hair
    final hairLight = switch (style) {
      CharacterVisualStyle.tobiHero => const Color(0xFFD5F0E3),
      CharacterVisualStyle.kodaCyber => const Color(0xFF4FB3BF),
      CharacterVisualStyle.hakeemSage => const Color(0xFFF8FAFC),
      CharacterVisualStyle.rawiStoryteller => const Color(0xFFB45309),
      CharacterVisualStyle.lulwaTutor => const Color(0xFFA16207),
      CharacterVisualStyle.zaynBuddy => const Color(0xFF574032),
      _ => Color.lerp(p, Colors.white, 0.32)!,
    };
    final hairMid = switch (style) {
      CharacterVisualStyle.tobiHero => const Color(0xFF81CFC2),
      CharacterVisualStyle.kodaCyber => const Color(0xFF1E5566),
      CharacterVisualStyle.hakeemSage => const Color(0xFFE2E8F0),
      CharacterVisualStyle.rawiStoryteller => const Color(0xFF78350F),
      CharacterVisualStyle.lulwaTutor => const Color(0xFF713F12),
      CharacterVisualStyle.zaynBuddy => const Color(0xFF2D1E17),
      _ => p,
    };
    final hairDark = Color.lerp(hairMid, _ink, 0.45)!;

    final hair = Path()
      ..moveTo(148 + frontShift * 0.4, 134)
      ..cubicTo(138, 92, 146, 52, 174, 38)
      ..cubicTo(190, 26, 212, 26, 228, 38)
      ..cubicTo(254, 52, 262, 92, 252 + frontShift * 0.4, 134)
      ..lineTo(240 + frontShift, 108)
      ..lineTo(224 + frontShift, 132)
      ..lineTo(202 + frontShift, 98)
      ..lineTo(178 + frontShift, 132)
      ..lineTo(160 + frontShift, 108)
      ..close();
    _fill(
      canvas,
      hair,
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [hairLight, hairMid, hairDark],
      ),
      outline: _ink,
      strokeWidth: 2.8,
    );

    // Specular hair highlights
    final shine = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(170 + frontShift * 0.7, 72),
      Offset(190 + frontShift * 0.7, 56),
      shine,
    );
    canvas.drawLine(
      Offset(214 + frontShift * 0.7, 56),
      Offset(234 + frontShift * 0.7, 72),
      shine,
    );

    // Side lock swaying with hairSway
    final sway = pose.hairSway;
    final sideLock = Path()
      ..moveTo(246 + frontShift * 0.5, 92)
      ..cubicTo(260 + sway * 0.4, 114, 258 + sway, 142, 246 + sway, 162)
      ..lineTo(238 + sway * 0.6, 144)
      ..close();
    canvas.drawPath(sideLock, Paint()..color = hairMid);

    if (style == CharacterVisualStyle.kodaCyber ||
        style == CharacterVisualStyle.zaynBuddy) {
      final visor = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          156 + frontShift * 1.1,
          112,
          244 + frontShift * 1.1,
          142,
        ),
        const Radius.circular(12),
      );
      canvas.drawRRect(visor, Paint()..color = a.withValues(alpha: 0.36));
      canvas.drawRRect(
        visor,
        Paint()
          ..color = a
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      // Visor diagonal gleam
      canvas.drawLine(
        Offset(168 + frontShift * 1.1, 118),
        Offset(186 + frontShift * 1.1, 136),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.65)
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }

    if (style == CharacterVisualStyle.kodaCyber) {
      // Over-ear cyber headphones
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(134 + frontShift * 0.3, 114, 148 + frontShift * 0.3, 152),
          const Radius.circular(6),
        ),
        Paint()..color = _ink,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(252 + frontShift * 0.3, 114, 266 + frontShift * 0.3, 152),
          const Radius.circular(6),
        ),
        Paint()..color = _ink,
      );
      canvas.drawCircle(
        Offset(141 + frontShift * 0.3, 133),
        4,
        Paint()..color = a,
      );
      canvas.drawCircle(
        Offset(259 + frontShift * 0.3, 133),
        4,
        Paint()..color = a,
      );
    } else if (style == CharacterVisualStyle.lulwaTutor) {
      // Beret hat
      final beret = Path()
        ..moveTo(146 + frontShift * 0.5, 76)
        ..cubicTo(156, 32, 244, 26, 262 + frontShift * 0.5, 72)
        ..cubicTo(234, 82, 174, 82, 146 + frontShift * 0.5, 76)
        ..close();
      _fill(
        canvas,
        beret,
        LinearGradient(colors: [a, p]),
        outline: _ink,
        strokeWidth: 2.6,
      );
      _star(canvas, Offset(234 + frontShift * 0.6, 56), 7, _gold);
    } else if (style == CharacterVisualStyle.hakeemSage) {
      // Crisp Sudanese White Emama (Turban) with Nubian Gold Rim
      final turban = Path()
        ..moveTo(140 + frontShift * 0.45, 92)
        ..cubicTo(136, 36, 172, 20, 200, 20)
        ..cubicTo(228, 20, 264, 36, 260 + frontShift * 0.45, 92)
        ..quadraticBezierTo(200 + frontShift * 0.5, 82, 140 + frontShift * 0.45, 92)
        ..close();
      _fill(
        canvas,
        turban,
        const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFE9EDF2), Color(0xFFCBD5E1)],
        ),
        outline: const Color(0xFF94A3B8),
        strokeWidth: 1.8,
      );
      final wrapLine = Paint()
        ..color = const Color(0xFF94A3B8).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(152 + frontShift * 0.45, 62),
        Offset(248 + frontShift * 0.45, 76),
        wrapLine,
      );
      canvas.drawLine(
        Offset(154 + frontShift * 0.45, 78),
        Offset(246 + frontShift * 0.45, 58),
        wrapLine,
      );
      _star(canvas, Offset(200 + frontShift * 0.7, 72), 6.5, _gold);
    }
  }

  void _drawThinkingOrbs(Canvas canvas) {
    final phase = pose.thoughtPhase;
    final base = const Offset(276, 86);
    for (var i = 0; i < 3; i++) {
      final bob = math.sin(phase * 4.5 + i * 1.1) * 4.0;
      final radius = 4.0 + i * 2.4;
      final center = Offset(base.dx + i * 16.0, base.dy - i * 14.0 + bob);
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = character.accentColor.withValues(alpha: 0.85),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = _ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  void _fill(
    Canvas canvas,
    Path path,
    Gradient gradient, {
    required Color outline,
    double strokeWidth = 2.4,
  }) {
    canvas.drawPath(
      path,
      Paint()
        ..shader = gradient.createShader(path.getBounds())
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _star(Canvas canvas, Offset center, double radius, Color color) {
    final path = Path();
    for (var index = 0; index < 8; index++) {
      final angle = index * math.pi / 4 - math.pi / 2;
      final distance = index.isEven ? radius : radius * 0.36;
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
  bool shouldRepaint(covariant _ArticulatedCharacterPainter oldDelegate) =>
      oldDelegate.character.id != character.id || oldDelegate.mood != mood;
}
