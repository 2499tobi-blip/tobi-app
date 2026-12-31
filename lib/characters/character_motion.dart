import 'dart:math' as math;

enum CharacterMood {
  idle,
  thinking,
  speaking,
  happy,
  loving,
  sad,
  annoyed,
}

CharacterMood moodFromEmotionLabel(String emotion) {
  switch (emotion.trim().toLowerCase()) {
    case 'happy':
    case 'excited':
    case 'proud':
    case 'cheerful':
      return CharacterMood.happy;
    case 'loving':
    case 'warm':
    case 'grateful':
      return CharacterMood.loving;
    case 'sad':
    case 'hurt':
      return CharacterMood.sad;
    case 'annoyed':
    case 'angry':
      return CharacterMood.annoyed;
    default:
      return CharacterMood.idle;
  }
}

String labelForCharacterMood(CharacterMood mood, int affection) {
  return switch (mood) {
    CharacterMood.loving => 'مبسوط ومحب 🥰 ($affection%)',
    CharacterMood.happy => 'فرحان شديد 😄 ($affection%)',
    CharacterMood.sad => 'زعلان وحزين 😔 ($affection%)',
    CharacterMood.annoyed => 'متضايق شوية 😒 ($affection%)',
    CharacterMood.thinking => 'بيفكر بعمق 🤔',
    CharacterMood.speaking => 'بيتكلم معاك 🗣️',
    CharacterMood.idle =>
      affection >= 85 ? 'مبسوط معاك 😊 ($affection%)' : 'رايق وجاهز ✨ ($affection%)',
  };
}

enum QuestionTopic {
  general,
  coding,
  greeting,
  deepQuestion,
  creative,
}

enum CharacterAction {
  relaxed,
  lookLeftRight,
  scratchHead,
  thinkChin,
  hmmPonder,
  explainHands,
  wave,
  shrugAdjust,
  nodYes,
  happyBounce,
  leanInListen,
  dramaticSway,
  eurekaPop,
}

enum HandPose {
  relaxed,
  openPalm,
  scratch,
  chinTouch,
  wave,
  point,
}

const List<String> sudaneseThinkingLines = [
  'ممم...',
  'حسناً...',
  'دعني أفكر لحظة...',
  'أرتّب الإجابة الآن...',
];

String thinkingBubbleForElapsed(double elapsedSeconds) {
  final idx = ((elapsedSeconds / 1.15).floor()) % sudaneseThinkingLines.length;
  return sudaneseThinkingLines[idx < 0 ? 0 : idx];
}

QuestionTopic classifyQuestionTopic(String question) {
  final q = question.trim().toLowerCase();
  if (q.isEmpty) return QuestionTopic.general;

  if (RegExp(
    r'(مرحب|أهل|اهل|هلا|سلام|كيف حال|كيفنك|أخبارك|اخبارك|ازيك|صباح|مساء|ونسة|نكت|ضحك|حباب|hello|hi\b|hey\b|joke)',
  ).hasMatch(q)) {
    return QuestionTopic.greeting;
  }
  if (RegExp(
    r'(كود|برمج|خطأ|بايثون|جافا|فلاتر|دارت|تطبيق|سيرفر|api|code|bug|debug|sql|flutter|python|dart|js)',
  ).hasMatch(q)) {
    return QuestionTopic.coding;
  }
  if (RegExp(
    r'(قصة|حكاي|شعر|قصيد|سيناريو|ألف|تخيل|إبداع|ابداع|رسم|أغني|اغني|story|poem|creative|write)',
  ).hasMatch(q)) {
    return QuestionTopic.creative;
  }
  if (RegExp(
    r'(ليش|لماذا|كيف|شنو|وين|داير|عاوز|قارن|مقارن|حلل|صعب|مشكلة|خطة|قرار|معنى|اشرح|؟|\?|why|how|compare|explain)',
  ).hasMatch(q)) {
    return QuestionTopic.deepQuestion;
  }
  return QuestionTopic.general;
}

class CharacterPose {
  const CharacterPose({
    this.breath = 0.0,
    this.floatY = 0.0,
    this.torsoLean = 0.0,
    this.torsoShiftX = 0.0,
    this.headYaw = 0.0,
    this.headPitch = 0.0,
    this.headTilt = 0.0,
    this.headNod = 0.0,
    this.zoomScale = 1.0,
    this.eyeGazeX = 0.0,
    this.eyeGazeY = 0.0,
    this.blink = 0.0,
    this.browRaise = 0.0,
    this.mouthOpen = 0.0,
    this.hmmPulse = 0.0,
    this.leftShoulderAngle = 0.22,
    this.leftElbowAngle = 0.25,
    this.leftHandPose = HandPose.relaxed,
    this.rightShoulderAngle = -0.22,
    this.rightElbowAngle = -0.25,
    this.rightHandPose = HandPose.relaxed,
    this.capeSway = 0.0,
    this.hairSway = 0.0,
    this.activeAction = CharacterAction.relaxed,
    this.thoughtPhase = 0.0,
    this.speechPulse = 0.0,
  });

  final double breath;
  final double floatY;
  final double torsoLean;
  final double torsoShiftX;
  final double headYaw;
  final double headPitch;
  final double headTilt;
  final double headNod;
  final double zoomScale;
  final double eyeGazeX;
  final double eyeGazeY;
  final double blink;
  final double browRaise;
  final double mouthOpen;
  final double hmmPulse;
  final double leftShoulderAngle;
  final double leftElbowAngle;
  final HandPose leftHandPose;
  final double rightShoulderAngle;
  final double rightElbowAngle;
  final HandPose rightHandPose;
  final double capeSway;
  final double hairSway;
  final CharacterAction activeAction;
  final double thoughtPhase;
  final double speechPulse;

  CharacterPose lerpTo(CharacterPose target, double t) {
    final clamped = t.clamp(0.0, 1.0);
    double mix(double a, double b) => a + (b - a) * clamped;
    return CharacterPose(
      breath: target.breath,
      floatY: mix(floatY, target.floatY),
      torsoLean: mix(torsoLean, target.torsoLean),
      torsoShiftX: mix(torsoShiftX, target.torsoShiftX),
      headYaw: mix(headYaw, target.headYaw),
      headPitch: mix(headPitch, target.headPitch),
      headTilt: mix(headTilt, target.headTilt),
      headNod: mix(headNod, target.headNod),
      zoomScale: mix(zoomScale, target.zoomScale),
      eyeGazeX: mix(eyeGazeX, target.eyeGazeX),
      eyeGazeY: mix(eyeGazeY, target.eyeGazeY),
      blink: target.blink,
      browRaise: mix(browRaise, target.browRaise),
      mouthOpen: mix(mouthOpen, target.mouthOpen),
      hmmPulse: mix(hmmPulse, target.hmmPulse),
      leftShoulderAngle: mix(leftShoulderAngle, target.leftShoulderAngle),
      leftElbowAngle: mix(leftElbowAngle, target.leftElbowAngle),
      leftHandPose: clamped > 0.45 ? target.leftHandPose : leftHandPose,
      rightShoulderAngle: mix(rightShoulderAngle, target.rightShoulderAngle),
      rightElbowAngle: mix(rightElbowAngle, target.rightElbowAngle),
      rightHandPose: clamped > 0.45 ? target.rightHandPose : rightHandPose,
      capeSway: mix(capeSway, target.capeSway),
      hairSway: mix(hairSway, target.hairSway),
      activeAction: target.activeAction,
      thoughtPhase: target.thoughtPhase,
      speechPulse: target.speechPulse,
    );
  }
}

/// Generates lively, randomized multi-joint motion targets driven by [CharacterMood]
/// and the active [QuestionTopic].
class CharacterPoseEngine {
  CharacterPoseEngine({int? seed}) : _random = math.Random(seed);

  final math.Random _random;

  CharacterMood _mood = CharacterMood.idle;
  QuestionTopic _topic = QuestionTopic.general;
  CharacterAction _action = CharacterAction.explainHands;
  double _elapsed = 0.0;
  double _actionStart = 0.0;
  double _actionDuration = 1.6;
  double _nextBlinkAt = 1.8;
  double _blinkDuration = 0.16;
  double _lookDirection = 1.0;
  double _gestureBias = 1.0;

  CharacterPose _currentPose = const CharacterPose();

  CharacterPose get currentPose => _currentPose;
  CharacterAction get currentAction => _action;
  QuestionTopic get currentTopic => _topic;

  void setMood(CharacterMood mood) {
    if (_mood == mood) return;
    final previous = _mood;
    _mood = mood;
    if (mood == CharacterMood.speaking && previous == CharacterMood.thinking) {
      _pickFrom(
        const [CharacterAction.eurekaPop],
        forceDifferent: false,
        minSec: 1.0,
        maxSec: 1.4,
      );
      return;
    }
    if (mood == CharacterMood.thinking) {
      _pickFrom(
        const [CharacterAction.hmmPonder, CharacterAction.thinkChin],
        forceDifferent: false,
        minSec: 1.0,
        maxSec: 1.5,
      );
      return;
    }
    _pickNextAction(forceDifferent: true);
  }

  void setQuestionContext(String question) {
    final nextTopic = classifyQuestionTopic(question);
    _topic = nextTopic;
    _pickNextAction(forceDifferent: true);
  }

  void triggerRandomAction() {
    const allDynamic = [
      CharacterAction.wave,
      CharacterAction.scratchHead,
      CharacterAction.lookLeftRight,
      CharacterAction.thinkChin,
      CharacterAction.hmmPonder,
      CharacterAction.explainHands,
      CharacterAction.nodYes,
      CharacterAction.happyBounce,
      CharacterAction.leanInListen,
      CharacterAction.dramaticSway,
      CharacterAction.eurekaPop,
      CharacterAction.shrugAdjust,
    ];
    _pickFrom(allDynamic, forceDifferent: true, minSec: 1.4, maxSec: 2.1);
  }

  CharacterPose step(double dtSeconds) {
    final dt = dtSeconds.clamp(0.0, 0.05);
    _elapsed += dt;

    if (_elapsed - _actionStart >= _actionDuration) {
      _pickNextAction(forceDifferent: true);
    }

    final blinkValue = _computeBlink();
    final target = _computeTargetPose(blinkValue);
    final smoothness = 1.0 - math.exp(-dt * 9.5);
    _currentPose = _currentPose.lerpTo(target, smoothness);
    return _currentPose;
  }

  void _pickNextAction({bool forceDifferent = false}) {
    final pool = switch (_mood) {
      CharacterMood.idle => switch (_topic) {
          QuestionTopic.greeting => const [
              CharacterAction.wave,
              CharacterAction.happyBounce,
              CharacterAction.nodYes,
              CharacterAction.lookLeftRight,
              CharacterAction.explainHands,
            ],
          QuestionTopic.coding => const [
              CharacterAction.thinkChin,
              CharacterAction.scratchHead,
              CharacterAction.lookLeftRight,
              CharacterAction.hmmPonder,
              CharacterAction.explainHands,
            ],
          QuestionTopic.creative => const [
              CharacterAction.dramaticSway,
              CharacterAction.lookLeftRight,
              CharacterAction.explainHands,
              CharacterAction.happyBounce,
              CharacterAction.eurekaPop,
            ],
          QuestionTopic.deepQuestion => const [
              CharacterAction.scratchHead,
              CharacterAction.hmmPonder,
              CharacterAction.thinkChin,
              CharacterAction.lookLeftRight,
              CharacterAction.shrugAdjust,
            ],
          QuestionTopic.general => const [
              CharacterAction.explainHands,
              CharacterAction.lookLeftRight,
              CharacterAction.scratchHead,
              CharacterAction.thinkChin,
              CharacterAction.wave,
              CharacterAction.hmmPonder,
              CharacterAction.happyBounce,
              CharacterAction.nodYes,
              CharacterAction.shrugAdjust,
            ],
        },
      CharacterMood.thinking => switch (_topic) {
          QuestionTopic.coding => const [
              CharacterAction.hmmPonder,
              CharacterAction.thinkChin,
              CharacterAction.scratchHead,
              CharacterAction.lookLeftRight,
              CharacterAction.leanInListen,
            ],
          QuestionTopic.creative => const [
              CharacterAction.hmmPonder,
              CharacterAction.dramaticSway,
              CharacterAction.scratchHead,
              CharacterAction.lookLeftRight,
              CharacterAction.thinkChin,
            ],
          _ => const [
              CharacterAction.hmmPonder,
              CharacterAction.scratchHead,
              CharacterAction.thinkChin,
              CharacterAction.lookLeftRight,
              CharacterAction.shrugAdjust,
            ],
        },
      CharacterMood.happy || CharacterMood.loving => const [
          CharacterAction.happyBounce,
          CharacterAction.wave,
          CharacterAction.eurekaPop,
          CharacterAction.nodYes,
        ],
      CharacterMood.sad || CharacterMood.annoyed => const [
          CharacterAction.shrugAdjust,
          CharacterAction.lookLeftRight,
          CharacterAction.hmmPonder,
        ],
      CharacterMood.speaking => switch (_topic) {
          QuestionTopic.greeting => const [
              CharacterAction.happyBounce,
              CharacterAction.wave,
              CharacterAction.nodYes,
              CharacterAction.explainHands,
              CharacterAction.lookLeftRight,
            ],
          QuestionTopic.coding => const [
              CharacterAction.explainHands,
              CharacterAction.nodYes,
              CharacterAction.lookLeftRight,
              CharacterAction.leanInListen,
              CharacterAction.eurekaPop,
            ],
          QuestionTopic.creative => const [
              CharacterAction.dramaticSway,
              CharacterAction.explainHands,
              CharacterAction.lookLeftRight,
              CharacterAction.eurekaPop,
              CharacterAction.happyBounce,
            ],
          QuestionTopic.deepQuestion => const [
              CharacterAction.explainHands,
              CharacterAction.nodYes,
              CharacterAction.scratchHead,
              CharacterAction.lookLeftRight,
              CharacterAction.eurekaPop,
              CharacterAction.shrugAdjust,
            ],
          QuestionTopic.general => const [
              CharacterAction.explainHands,
              CharacterAction.lookLeftRight,
              CharacterAction.nodYes,
              CharacterAction.happyBounce,
              CharacterAction.dramaticSway,
              CharacterAction.wave,
              CharacterAction.scratchHead,
              CharacterAction.leanInListen,
            ],
        },
    };

    final minSec = _mood == CharacterMood.speaking
        ? 0.95
        : _mood == CharacterMood.thinking
            ? 1.05
            : 1.25;
    final maxSec = _mood == CharacterMood.speaking
        ? 1.75
        : _mood == CharacterMood.thinking
            ? 1.75
            : 2.10;
    _pickFrom(pool, forceDifferent: forceDifferent, minSec: minSec, maxSec: maxSec);
  }

  void _pickFrom(
    List<CharacterAction> options, {
    required bool forceDifferent,
    required double minSec,
    required double maxSec,
  }) {
    var next = options[_random.nextInt(options.length)];
    if (forceDifferent && options.length > 1 && next == _action) {
      next = options[(options.indexOf(next) + 1) % options.length];
    }
    _action = next;
    _actionStart = _elapsed;
    _actionDuration = minSec + _random.nextDouble() * (maxSec - minSec);
    _lookDirection = _random.nextBool() ? 1.0 : -1.0;
    _gestureBias = _random.nextBool() ? 1.0 : -1.0;
  }

  double _computeBlink() {
    if (_elapsed >= _nextBlinkAt + _blinkDuration) {
      final doubleBlink = _random.nextDouble() < 0.22;
      _nextBlinkAt =
          _elapsed + (doubleBlink ? 0.28 : 2.0 + _random.nextDouble() * 2.8);
      _blinkDuration = 0.14 + _random.nextDouble() * 0.05;
      return 0.0;
    }
    if (_elapsed < _nextBlinkAt) return 0.0;
    final progress = (_elapsed - _nextBlinkAt) / _blinkDuration;
    return math.sin(progress.clamp(0.0, 1.0) * math.pi);
  }

  CharacterPose _computeTargetPose(double blinkValue) {
    final t = _elapsed;
    final actionElapsed = t - _actionStart;
    final actionProgress =
        (_actionDuration <= 0 ? 1.0 : actionElapsed / _actionDuration)
            .clamp(0.0, 1.0);

    final breath = (math.sin(t * 2.4) + 1.0) * 0.5;
    var floatY = math.sin(t * 2.2) * 7.0;
    final capeSway = math.sin(t * 1.9) * 8.0 + math.cos(t * 3.1) * 3.0;
    final hairSway = math.sin(t * 2.3 + 0.6) * 5.5;

    final isSpeaking = _mood == CharacterMood.speaking;
    final isThinking = _mood == CharacterMood.thinking ||
        _action == CharacterAction.hmmPonder ||
        _action == CharacterAction.thinkChin ||
        _action == CharacterAction.scratchHead;
    final speechWave = isSpeaking
        ? ((math.sin(t * 14.0) * 0.45 +
                    math.sin(t * 22.0) * 0.35 +
                    math.sin(t * 9.0) * 0.20) +
                0.78)
            .clamp(0.15, 1.0)
        : 0.0;
    final speechPulse = isSpeaking ? (math.sin(t * 10.0) + 1.0) * 0.5 : 0.0;
    final hmmPulse = !isSpeaking && isThinking
        ? (((math.sin(t * 9.0) * 0.5 + 0.5) *
                (0.45 + 0.55 * (math.sin(t * 3.0) * 0.5 + 0.5)))
            .clamp(0.0, 1.0))
        : 0.0;
    var browRaise = isSpeaking
        ? speechPulse * 0.85
        : _action == CharacterAction.eurekaPop
            ? 1.0
            : isThinking
                ? -0.45 + math.sin(t * 3.2) * 0.35
                : math.sin(t * 1.4) * 0.25;

    var torsoLean = math.sin(t * 1.4) * 0.04;
    var torsoShiftX = math.sin(t * 1.2) * 6.0;
    var headYaw = math.sin(t * 0.9) * 0.24;
    var headPitch = math.sin(t * 1.5) * 0.04;
    var headTilt = math.sin(t * 1.3) * 0.06;
    var headNod = isSpeaking ? math.sin(t * 7.2) * 5.0 : math.sin(t * 2.4) * 2.2;
    var zoomScale = 1.0 + breath * 0.025;
    var eyeGazeX = math.sin(t * 1.5) * 0.35;
    var eyeGazeY = math.cos(t * 1.1) * 0.16;

    var leftShoulder = 0.24 + math.sin(t * 2.2) * 0.10;
    var leftElbow = 0.34 + math.cos(t * 2.2) * 0.10;
    var leftHand = HandPose.openPalm;

    var rightShoulder = -0.24 - math.sin(t * 2.2 + 0.5) * 0.10;
    var rightElbow = -0.34 - math.cos(t * 2.2 + 0.5) * 0.10;
    var rightHand = HandPose.openPalm;

    switch (_action) {
      case CharacterAction.relaxed:
        if (isSpeaking) {
          leftShoulder = 0.56 + math.sin(t * 5.0) * 0.22;
          leftElbow = 1.04 + math.cos(t * 4.6) * 0.32;
          leftHand = HandPose.openPalm;
          rightShoulder = -0.56 - math.cos(t * 4.8) * 0.22;
          rightElbow = -1.04 - math.sin(t * 4.4) * 0.32;
          rightHand = HandPose.openPalm;
        }

      case CharacterAction.lookLeftRight:
        // Distinct left-right scanning turn ("يتلفت يمين وشمال")
        final sweep = math.sin(actionProgress * math.pi * 2.0) * _lookDirection;
        headYaw = sweep * 0.96;
        headTilt = sweep * 0.16;
        torsoLean = sweep * 0.075;
        torsoShiftX = sweep * 15.0;
        zoomScale = 1.03 + sweep.abs() * 0.03;
        eyeGazeX = sweep * 0.95;
        eyeGazeY = -0.14;
        browRaise = sweep.abs() * 0.55;
        leftShoulder = 0.45 + sweep * 0.24;
        leftElbow = 0.85 + sweep.abs() * 0.35;
        leftHand = HandPose.openPalm;
        rightShoulder = -0.45 + sweep * 0.24;
        rightElbow = -0.85 - sweep.abs() * 0.35;
        rightHand = HandPose.openPalm;

      case CharacterAction.scratchHead:
        // Puzzled head tilt + rhythmic scratch ("يحك رأسه")
        final rub = math.sin(t * 12.0);
        headTilt = 0.22 + rub * 0.05;
        headYaw = -0.52 * _lookDirection;
        headPitch = 0.08;
        torsoLean = -0.06;
        torsoShiftX = -10.0 * _lookDirection;
        floatY = rub.abs() * 4.0;
        zoomScale = 1.04;
        eyeGazeX = -0.60 * _lookDirection;
        eyeGazeY = -0.55;
        browRaise = -0.35 + rub.abs() * 0.4;
        rightShoulder = -2.52 + rub * 0.06;
        rightElbow = -1.35 + rub * 0.14;
        rightHand = HandPose.scratch;
        leftShoulder = 0.34 + math.sin(t * 2.5) * 0.08;
        leftElbow = 0.72;
        leftHand = isSpeaking ? HandPose.openPalm : HandPose.relaxed;

      case CharacterAction.thinkChin:
        // Thoughtful pondering tilt + gaze up
        headTilt = -0.18 * _lookDirection;
        headYaw = 0.48 * _lookDirection;
        headPitch = -0.10;
        torsoLean = 0.05 * _lookDirection;
        torsoShiftX = 8.0 * _lookDirection;
        zoomScale = 1.05;
        eyeGazeX = 0.58 * _lookDirection;
        eyeGazeY = -0.65;
        rightShoulder = -1.00;
        rightElbow = -1.35 + math.sin(t * 3.4) * 0.08;
        rightHand = HandPose.chinTouch;
        leftShoulder = 0.44;
        leftElbow = 1.18;
        leftHand = HandPose.relaxed;

      case CharacterAction.hmmPonder:
        // Classic "Mmm... mm-mm-mm" human thinking cadence
        final cycle = math.sin(t * 3.6);
        headTilt = 0.17 * _lookDirection + cycle * 0.06;
        headYaw = 0.38 * math.sin(t * 2.1) * _lookDirection;
        headNod = math.sin(t * 6.4) * 3.5;
        torsoLean = 0.04 * cycle;
        torsoShiftX = 6.0 * cycle;
        eyeGazeX = math.sin(t * 2.6) * 0.72;
        eyeGazeY = -0.68;
        browRaise = -0.60 + math.sin(t * 5.0) * 0.25;
        rightShoulder = -1.05;
        rightElbow = -1.42 + math.sin(t * 7.5) * 0.10;
        rightHand = HandPose.chinTouch;
        leftShoulder = 0.48;
        leftElbow = 1.24;
        leftHand = HandPose.openPalm;

      case CharacterAction.explainHands:
        // Energetic conversational gestures + lively head sway
        final beatA = math.sin(t * 5.8);
        final beatB = math.cos(t * 4.8);
        torsoLean = beatA * 0.08 * _gestureBias;
        torsoShiftX = beatB * 13.0;
        floatY = beatA.abs() * -8.0;
        headYaw = beatB * 0.62;
        headTilt = beatA * 0.14;
        headPitch = beatA * 0.10;
        headNod = math.sin(t * 8.0) * 6.0;
        zoomScale = 1.04 + beatA.abs() * 0.04;
        eyeGazeX = beatB * 0.55;
        browRaise = 0.45 + beatA.abs() * 0.4;
        leftShoulder = 0.72 + beatA * 0.38;
        leftElbow = 1.12 + beatB * 0.38;
        leftHand = beatA > 0.35 ? HandPose.point : HandPose.openPalm;
        rightShoulder = -0.72 - beatB * 0.38;
        rightElbow = -1.12 - beatA * 0.38;
        rightHand = beatB > 0.35 ? HandPose.point : HandPose.openPalm;

      case CharacterAction.wave:
        final waveSwing = math.sin(t * 10.0);
        headTilt = -0.14 * _gestureBias;
        headYaw = 0.32 * _gestureBias;
        torsoLean = -0.05 * _gestureBias;
        torsoShiftX = waveSwing * 7.0;
        floatY = -math.sin(actionProgress * math.pi) * 8.0;
        zoomScale = 1.05;
        browRaise = 0.65;
        rightShoulder = -2.25 + waveSwing * 0.18;
        rightElbow = -0.65 + waveSwing * 0.28;
        rightHand = HandPose.wave;
        leftShoulder = 0.36;
        leftElbow = 0.68;
        leftHand = HandPose.openPalm;

      case CharacterAction.shrugAdjust:
        final lift = math.sin(actionProgress * math.pi);
        torsoLean = 0.05 * _gestureBias;
        headTilt = 0.20 * _gestureBias * lift;
        headYaw = 0.58 * _gestureBias * lift;
        floatY = -lift * 10.0;
        browRaise = 0.75 * lift;
        leftShoulder = 0.34 + lift * 0.56;
        leftElbow = 0.52 + lift * 0.82;
        leftHand = HandPose.openPalm;
        rightShoulder = -0.34 - lift * 0.56;
        rightElbow = -0.52 - lift * 0.82;
        rightHand = HandPose.openPalm;

      case CharacterAction.nodYes:
        // Clear double affirmative nod
        final nodWave = math.sin(actionProgress * math.pi * 4.0);
        headPitch = nodWave * 0.18;
        headNod = nodWave * 11.0;
        floatY = nodWave * 8.0;
        torsoLean = nodWave * 0.03;
        zoomScale = 1.03 + nodWave.abs() * 0.03;
        browRaise = 0.45 * nodWave.abs();
        leftShoulder = 0.42;
        leftElbow = 0.78 + nodWave * 0.15;
        leftHand = HandPose.openPalm;
        rightShoulder = -0.42;
        rightElbow = -0.78 - nodWave * 0.15;
        rightHand = HandPose.openPalm;

      case CharacterAction.happyBounce:
        // Joyful upbeat hop & playful tilt
        final hop = math.sin(t * 7.5).abs();
        final rock = math.sin(t * 3.8);
        floatY = -hop * 14.0;
        headNod = -hop * 6.0;
        headTilt = rock * 0.16;
        headYaw = rock * 0.42;
        torsoShiftX = rock * 12.0;
        zoomScale = 1.04 + hop * 0.05;
        browRaise = 0.55 + hop * 0.35;
        leftShoulder = 0.48 + hop * 0.24;
        leftElbow = 0.88;
        leftHand = HandPose.wave;
        rightShoulder = -0.48 - hop * 0.24;
        rightElbow = -0.88;
        rightHand = HandPose.wave;

      case CharacterAction.leanInListen:
        // Curious lean closer to user
        final bell = math.sin(actionProgress * math.pi);
        zoomScale = 1.02 + bell * 0.10;
        headTilt = -0.15 * _lookDirection * bell;
        headYaw = 0.36 * _lookDirection * bell;
        headPitch = -0.06 * bell;
        torsoShiftX = 8.0 * _lookDirection * bell;
        floatY = 4.0 * bell;
        browRaise = 0.40 * bell;

      case CharacterAction.dramaticSway:
        // Smooth figure-8 storytelling camera & body glide
        final sx = math.sin(t * 2.4) * _gestureBias;
        final sy = math.sin(t * 4.8);
        torsoShiftX = sx * 16.0;
        floatY = sy * 10.0;
        headYaw = sx * 0.68;
        headTilt = sx * 0.15;
        torsoLean = sx * 0.07;
        zoomScale = 1.03 + (sy + 1) * 0.025;
        leftShoulder = 0.55 + sx * 0.25;
        leftElbow = 0.90;
        leftHand = HandPose.openPalm;
        rightShoulder = -0.55 + sx * 0.25;
        rightElbow = -0.90;
        rightHand = HandPose.openPalm;

      case CharacterAction.eurekaPop:
        // Quick "aha!" realization pop when reply arrives
        final env = math.sin(actionProgress * math.pi);
        zoomScale = 1.0 + env * 0.12;
        floatY = -env * 14.0;
        headPitch = -env * 0.14;
        headTilt = env * 0.12 * _gestureBias;
        headYaw = env * 0.28 * _gestureBias;
        browRaise = 0.95 * env;
        rightShoulder = -1.65;
        rightElbow = -0.55;
        rightHand = HandPose.point;
        leftShoulder = 0.48;
        leftElbow = 0.85;
        leftHand = HandPose.openPalm;
    }

    if (_mood == CharacterMood.happy || _mood == CharacterMood.loving) {
      floatY -= math.sin(t * 4.8).abs() * 5.0;
      browRaise = (browRaise + 0.45).clamp(-1.0, 1.0);
    } else if (_mood == CharacterMood.sad) {
      floatY += 4.5;
      headPitch = (headPitch + 0.15).clamp(-0.3, 0.3);
      browRaise = -0.78;
      leftShoulder = 0.14;
      rightShoulder = -0.14;
    } else if (_mood == CharacterMood.annoyed) {
      headYaw = (headYaw + 0.20).clamp(-1.0, 1.0);
      browRaise = -0.92;
    }

    return CharacterPose(
      breath: breath,
      floatY: floatY,
      torsoLean: torsoLean,
      torsoShiftX: torsoShiftX,
      headYaw: headYaw.clamp(-1.0, 1.0),
      headPitch: headPitch.clamp(-0.3, 0.3),
      headTilt: headTilt.clamp(-0.32, 0.32),
      headNod: headNod,
      zoomScale: zoomScale.clamp(0.95, 1.15),
      eyeGazeX: eyeGazeX.clamp(-1.0, 1.0),
      eyeGazeY: eyeGazeY.clamp(-1.0, 1.0),
      blink: blinkValue,
      browRaise: browRaise.clamp(-1.0, 1.0),
      mouthOpen: speechWave,
      hmmPulse: hmmPulse,
      leftShoulderAngle: leftShoulder,
      leftElbowAngle: leftElbow,
      leftHandPose: leftHand,
      rightShoulderAngle: rightShoulder,
      rightElbowAngle: rightElbow,
      rightHandPose: rightHand,
      capeSway: capeSway + torsoShiftX * 0.8,
      hairSway: hairSway + headYaw * 4.5,
      activeAction: _action,
      thoughtPhase: t,
      speechPulse: speechPulse,
    );
  }
}
