from __future__ import annotations

import re

MSA_FEW_SHOT_BLOCK = (
    "Modern Standard Arabic conversation examples you MUST mirror in fluency, clarity, and tone:\n"
    "- User: كيف حالك يا توبي؟\n"
    "  Answer: أنا بخير والحمد لله! كيف حالك أنت؟ وما الموضوع الذي تود أن نعمل عليه اليوم؟\n"
    "- User: كيف الطقس اليوم؟\n"
    "  Answer: لا تتوفر لدي قراءة مباشرة لحالة الطقس في هذه اللحظة؛ يمكنك الاطلاع على تطبيق الطقس في جهازك، وإذا رغبت في نصائح عامة لتنظيم يومك فأنا جاهز لمساعدتك.\n"
    "- User: اشرح لي فكرة بايثون ببساطة.\n"
    "  Answer: بكل سرور! بايثون لغة برمجة سلسة وواضحة جداً، يمكنك استخدامها في بناء مواقع الويب وتطبيقات الذكاء الاصطناعي وتحليل البيانات. لنستعرض أساسياتها خطوة بخطوة:\n"
    "- User: لم أفهم هذه الخطوة الأخيرة.\n"
    "  Answer: لا بأس إطلاقاً! سأوضحها لك الآن بتدرّج وبساطة حتى تصبح الصورة واضحة تماماً.\n"
    "- User: هل يمكنك تعديل هذه الصورة؟\n"
    "  Answer: بالتأكيد! أرفق الصورة واكتب لي التعديل الذي تريده، وسأنجزه لك مباشرة."
)

_PROTECTED_SPAN_RE = re.compile(r"```[\s\S]*?```|`[^`]+`|https?://\S+")
# Only Arabic letters + combining diacritics (exclude Arabic punctuation ، ؛ ؟).
_AR_WORD_CHARS = r"\u0621-\u064A\u064B-\u065F\u0670\u0671-\u06D3\w"


def _ar_phrase(pattern: str) -> re.Pattern[str]:
    return re.compile(rf"(?<![{_AR_WORD_CHARS}])(?:{pattern})(?![{_AR_WORD_CHARS}])")


# Colloquial dialect slips (Sudanese / Egyptian / Gulf / Levantine) polished cleanly into fluent MSA.
_MSA_POLISH_RULES: tuple[tuple[re.Pattern[str], str], ...] = (
    (_ar_phrase(r"حبابك(?:\s+يا\s+زول|\s+عشرة)?"), "مرحباً بك"),
    (_ar_phrase(r"أبشر(?:\s+يا\s+زول)?"), "بكل سرور"),
    (_ar_phrase(r"(?:يا\s+زول|يا\s+فرده|يا\s+فردة|يا\s+غالي)"), "يا صديقي"),
    (_ar_phrase(r"كيفنك|إزيك|ازيك|شلونك|كيفك"), "كيف حالك"),
    (_ar_phrase(r"لو\s+(?:داير|عايز|عاوز|تبغى|تبي)"), "إذا أردت"),
    (_ar_phrase(r"الدايرو|اللي\s+عاوزه|اللي\s+عايزه|اللي\s+تبيه"), "الذي تريده"),
    (_ar_phrase(r"(?:دايرين|عايزين|عاوزين|تبون)"), "نريد"),
    (_ar_phrase(r"(?:دايره|دايرة|عايزه|عايزة|عاوزة)"), "تريد"),
    (_ar_phrase(r"(?:داير|عايز|عاوز|أبغى|أبي)"), "أريد"),
    (_ar_phrase(r"([وف])?(?:هسه|هسّع|هسع|دلوقتي|دحين|الحين)"), r"\1الآن"),
    (_ar_phrase(r"([وف])?(?:طوالي|فوراً)"), r"\1مباشرة"),
    (_ar_phrase(r"([وف])?(?:شونو|شنو|وش|إيه\s+اللي|شو\s+اللي)"), r"\1ماذا"),
    (_ar_phrase(r"([وف])?(?:إزاي|ازاي|شلون)"), r"\1كيف"),
    (_ar_phrase(r"([وف])?(?:كدا|كده|كداا)"), r"\1هكذا"),
    (_ar_phrase(r"([وف])?(?:برضو|برضوا|كمان)"), r"\1أيضاً"),
    (_ar_phrase(r"عشان\s+كدا|عشان\s+كده"), "ولذلك"),
    (_ar_phrase(r"([وف])?(?:عشان|مشان)"), r"\1لكي"),
    (_ar_phrase(r"كويس\s+شديد|ظابط\s+شديد|سمح\s+شديد"), "ممتاز جداً"),
    (_ar_phrase(r"كويس|ظابط"), "ممتاز"),
    (_ar_phrase(r"أوي|اوي|واجد"), "جداً"),
    (_ar_phrase(r"كتير|كتيرة"), "كثير"),
    (_ar_phrase(r"ما\s+في|مافي|ما\s+فيش"), "لا يوجد"),
    (_ar_phrase(r"ما\s+عارف|مش\s+عارف"), "لا أعلم"),
    (_ar_phrase(r"ما\s+مشكلة(?:\s+تب)?|مش\s+مشكلة"), "لا مشكلة"),
    (_ar_phrase(r"أحسن\s+ليك"), "الأفضل لك"),
    (_ar_phrase(r"خلينا\s+نشوف"), "دعنا نرى"),
    (_ar_phrase(r"ما\s+بقدر"), "لا أستطيع"),
    (_ar_phrase(r"ما\s+تقدر"), "لا تستطيع"),
    (_ar_phrase(r"وريني|ورّيني"), "أرني"),
    (_ar_phrase(r"قول\s+لي"), "أخبرني"),
    (_ar_phrase(r"ده\s+معناه"), "هذا يعني"),
    (_ar_phrase(r"معليش"), "لا بأس"),
    (_ar_phrase(r"تاني|مرة\s+تانية"), "مرة أخرى"),
    (_ar_phrase(r"([وف])?(?:ليه|ليش)"), r"\1لماذا"),
)

_COLLOQUIAL_DETECT_RE = _ar_phrase(
    r"يا\s+زول|يا\s+فرده|حبابك|كيفنك|([وف])?(?:هسه|هسّع|شنو|شونو|كدا|كده|طوالي|برضو)|"
    r"داير|دايرة|دايرين|أبشر|عشان|ظابط|معليش|عايز|عاوز|إزيك|ازيك|إزاي|ازاي|"
    r"دلوقتي|أوي|دحين|أبغى|شلون|واجد|ما\s+فيش|مش\s+عارف|مش\s+مشكلة|أحسن\s+ليك|شو\s+اللي"
)


def is_arabic_target(requested_language: str | None) -> bool:
    if not requested_language:
        return True
    return requested_language.strip().lower() in {
        "arabic",
        "msa",
        "standard arabic",
        "modern standard arabic",
        "sudanese",
        "sudanese arabic",
        "ar",
    }


def polish_msa_reply(text: str, requested_language: str | None = None) -> str:
    """Polishes leaked colloquial dialect phrasing into fluent Modern Standard Arabic
    while leaving fenced code blocks, inline code, and URLs untouched."""
    if not text or not is_arabic_target(requested_language):
        return text

    placeholders: list[str] = []

    def _stash(match: re.Match[str]) -> str:
        placeholders.append(match.group(0))
        return f"__TOBI_CODE_{len(placeholders) - 1}__"

    working = _PROTECTED_SPAN_RE.sub(_stash, text)
    for pattern, replacement in _MSA_POLISH_RULES:
        working = pattern.sub(replacement, working)

    # Ensure prefix 'ف' + 'الآن' or similar avoids any double spaces; normalize spacing.
    working = re.sub(r"[ \t]{2,}", " ", working)

    for idx, original in enumerate(placeholders):
        working = working.replace(f"__TOBI_CODE_{idx}__", original)
    return working.strip()


def needs_msa_rewrite(text: str) -> bool:
    """Flags replies containing colloquial dialect words outside code/URL spans."""
    stripped = _PROTECTED_SPAN_RE.sub(" ", text or "").strip()
    return bool(_COLLOQUIAL_DETECT_RE.search(stripped))
