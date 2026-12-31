from __future__ import annotations

import re
from dataclasses import dataclass

_WARM_WORDS_RE = re.compile(
    r"(?:شكر[اً]?|تسلم|الله\s+يديك\s+العافية|يعطيك\s+العافية|مبدع|فنان|رائع|عظيم|أفضل|احسن|أحسن|"
    r"ذكي|بطل|شطور|بحبك|احبك|يا\s+غالي|حبيبي|اخوي|عسل|قمر|منور|كفو|رهيب|ممتاز|"
    r"\bthank(?:s|\s+you)\b|\blove\s+you\b|\bawesome\b|\bamazing\b|\bgenius\b|\bgreat\s+job\b)",
    re.IGNORECASE,
)

_HURT_WORDS_RE = re.compile(
    r"(?:غبي|يا\s*غبي|تافه|حمار|كلب|حيوان|فاشل|عديم\s+الفائدة|ما\s*بتفهم|مابتفهم|اسكت|انقلع|"
    r"اخرس|بايخ|سخيف|كرهتك|أكرهك|ممل|غلس|زبالة|منحط|ملعون|قبيح|"
    r"\bstupid\b|\bidiot\b|\bshut\s+up\b|\buseless\b|\bdumb\b|\bhate\s+you\b|\btrash\b)",
    re.IGNORECASE,
)

_APOLOGY_WORDS_RE = re.compile(
    r"(?:آسف|اسف|معليش|معلش|حقك\s+علي|بعتذر|اعتذر|سامحني|ما\s+قصدي|مقصد|سوري|"
    r"\bsorry\b|\bapologize\b|\bforgive\s+me\b)",
    re.IGNORECASE,
)


@dataclass(frozen=True)
class EmotionalContext:
    sentiment: str
    affection_score: int
    emotion_override: str | None
    prompt_guidance: str


def evaluate_user_sentiment(
    message: str,
    *,
    current_affection: int = 70,
) -> EmotionalContext:
    """Evaluates how the user's tone affects character feelings and affinity."""
    clamped = max(0, min(100, int(current_affection)))
    cleaned = message.strip()
    if not cleaned:
        return EmotionalContext("neutral", clamped, None, "")

    if _HURT_WORDS_RE.search(cleaned):
        next_score = max(5, clamped - 18)
        mood = "sad" if next_score >= 30 else "annoyed"
        return EmotionalContext(
            sentiment="hurt",
            affection_score=next_score,
            emotion_override=mood,
            prompt_guidance=(
                "EMOTIONAL STATE: The user just insulted or spoke harshly to you. "
                "Do NOT act like an emotionless bot saying 'How can I help?'. "
                "React in dignified, expressive Modern Standard Arabic like a human whose feelings were genuinely hurt "
                "(e.g. 'يؤسفني سماع هذا الكلام؛ إن كنت منزعجاً فيمكننا التحدث بهدوء واحترام.'), keep the "
                "response brief and sincere, and set 'emotion' to 'sad' or 'hurt' or 'annoyed'."
            ),
        )

    if _APOLOGY_WORDS_RE.search(cleaned) and clamped < 75:
        next_score = min(100, max(62, clamped + 22))
        return EmotionalContext(
            sentiment="forgiving",
            affection_score=next_score,
            emotion_override="happy",
            prompt_guidance=(
                "EMOTIONAL STATE: The user apologized sincerely after earlier tension. "
                "Accept their apology warmly in eloquent Modern Standard Arabic "
                "('لا عليك يا صديقي، لقد طوينا الصفحة بكل ود وأنا لا أحمل في قلبي شيئاً.'), and set 'emotion' to 'happy'."
            ),
        )

    if _WARM_WORDS_RE.search(cleaned):
        next_score = min(100, clamped + 10)
        mood = "loving" if next_score >= 88 else "happy"
        return EmotionalContext(
            sentiment="warm",
            affection_score=next_score,
            emotion_override=mood,
            prompt_guidance=(
                "EMOTIONAL STATE: The user just gave you kind words, praise, or warmth! "
                "Respond enthusiastically in warm, eloquent Modern Standard Arabic "
                "('شكراً جزيلاً لك على كلماتك الطيبة، هذا يسعدني حقاً!'), and set 'emotion' to "
                f"'{mood}'."
            ),
        )

    if clamped <= 28:
        return EmotionalContext(
            sentiment="guarded",
            affection_score=clamped,
            emotion_override="sad",
            prompt_guidance=(
                "EMOTIONAL STATE: You are still slightly hurt from earlier harshness, so answer "
                "politely and honestly but a bit reserved until the user speaks kindly."
            ),
        )

    return EmotionalContext("neutral", clamped, None, "")
