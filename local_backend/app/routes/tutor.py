from __future__ import annotations

from typing import Any, Literal

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from pydantic import BaseModel, Field

from ..auth import current_user
from ..ollama import _structured_llm_json
from ..arabic_fluency import polish_msa_reply
from .. import rag_store

router = APIRouter(prefix="/tutor", tags=["tutor"])

_MAX_RAG_FILE_BYTES = 100 * 1024 * 1024
_RAG_UPLOAD_CHUNK_BYTES = 2 * 1024 * 1024

ExplainStyle = Literal[
    "step_by_step",
    "concise",
    "simple",
    "deep",
    "examples",
    "mindmap",
]

_EXPLAIN_STYLE_INSTRUCTIONS: dict[str, str] = {
    "step_by_step": (
        "Explanation style: STEP-BY-STEP. Present numbered intermediate steps without skipping logic."
    ),
    "concise": (
        "Explanation style: CONCISE SUMMARY (مختصر وزبدة). Keep every step short, high-signal, "
        "exam-focused bullet takeaways with zero fluff."
    ),
    "simple": (
        "Explanation style: ULTRA-SIMPLE / ELI5 (مبسّط جداً). Explain as if to someone struggling for "
        "the first time using everyday analogies, gentle language, and crystal-clear mental pictures."
    ),
    "deep": (
        "Explanation style: DEEP ACADEMIC (شرح معمّق ومفصّل). Provide comprehensive background, "
        "derivations/mechanisms, edge cases, common traps, and precise terminology."
    ),
    "examples": (
        "Explanation style: WORKED EXAMPLES (بالأمثلة المحلولة). Focus heavily on 3-5 graded worked "
        "examples moving from easy to challenging with brief rules attached."
    ),
    "mindmap": (
        "Explanation style: CONCEPT MAP & COMPARISON (خريطة مفاهيم ونقاط). Structure the explanation "
        "as hierarchical pillars, relationships, key contrasts, and memory anchors."
    ),
}


class TutorLessonRequest(BaseModel):
    subject: str = Field(default="math", min_length=1, max_length=120)
    subject_label: str = Field(default="", max_length=160)
    stage: str = Field(default="", max_length=40)
    track: str = Field(default="", max_length=60)
    major: str = Field(default="", max_length=160)
    topic: str = Field(min_length=1, max_length=2500)
    level: Literal["beginner", "intermediate", "advanced"] = "intermediate"
    explain_style: ExplainStyle = "step_by_step"
    rag_doc_id: str = Field(default="", max_length=80)


class TutorExplainMoreRequest(BaseModel):
    subject: str = Field(default="general", max_length=120)
    subject_label: str = Field(default="", max_length=160)
    stage: str = Field(default="", max_length=40)
    major: str = Field(default="", max_length=160)
    level: Literal["beginner", "intermediate", "advanced"] = "intermediate"
    target_text: str = Field(min_length=1, max_length=4000)
    current_explanation: str = Field(default="", max_length=4000)
    mode: Literal["simpler", "deeper", "example", "analogy", "concise"] = "simpler"
    rag_doc_id: str = Field(default="", max_length=80)


class TutorCheckRequest(BaseModel):
    question: str = Field(min_length=1, max_length=1500)
    correct_answer: str = Field(min_length=1, max_length=1000)
    student_answer: str = Field(min_length=1, max_length=1000)
    subject: str = Field(default="general", max_length=120)


class TutorQuizRequest(BaseModel):
    subject: str = Field(default="math", min_length=1, max_length=120)
    subject_label: str = Field(default="", max_length=160)
    stage: str = Field(default="", max_length=40)
    track: str = Field(default="", max_length=60)
    major: str = Field(default="", max_length=160)
    topic: str = Field(min_length=1, max_length=2500)
    level: Literal["beginner", "intermediate", "advanced"] = "intermediate"
    lesson_context: str = Field(default="", max_length=6000)
    question_count: int = Field(default=10, ge=3, le=20)
    rag_doc_id: str = Field(default="", max_length=80)


class TutorQuizQuestionSubmission(BaseModel):
    id: int = 1
    skill_tag: str = Field(default="الفهم العام", max_length=120)
    question_ar: str = Field(default="", max_length=1500)
    options: list[str] = Field(default_factory=list, max_length=6)
    correct_index: int = Field(default=0, ge=0, le=5)
    selected_index: int = Field(default=-1, ge=-1, le=5)
    explanation_ar: str = Field(default="", max_length=1500)


class TutorQuizEvaluateRequest(BaseModel):
    title_ar: str = Field(default="اختبار تفاعلي", max_length=240)
    subject: str = Field(default="general", max_length=120)
    questions: list[TutorQuizQuestionSubmission] = Field(min_length=1, max_length=30)


class TutorFlashcardsRequest(BaseModel):
    subject: str = Field(default="math", min_length=1, max_length=120)
    subject_label: str = Field(default="", max_length=160)
    stage: str = Field(default="", max_length=40)
    track: str = Field(default="", max_length=60)
    major: str = Field(default="", max_length=160)
    topic: str = Field(min_length=1, max_length=2500)
    level: Literal["beginner", "intermediate", "advanced"] = "intermediate"
    lesson_context: str = Field(default="", max_length=6000)
    card_count: int = Field(default=8, ge=4, le=20)
    rag_doc_id: str = Field(default="", max_length=80)


def _polish_ar_text(value: Any) -> str:
    if not isinstance(value, str):
        return ""
    cleaned = value.strip()
    return polish_msa_reply(cleaned, "Arabic") if cleaned else ""


def _resolve_context_summary(
    *,
    subject: str,
    subject_label: str = "",
    stage: str = "",
    track: str = "",
    major: str = "",
    level: str = "intermediate",
) -> str:
    parts = [f"Subject: {subject_label.strip() or subject}"]
    stage_name = stage.strip() or {
        "beginner": "المرحلة الابتدائية (Primary / Elementary)",
        "intermediate": "المرحلة الثانوية (Secondary / High School)",
        "advanced": "المرحلة الجامعية (University)",
    }.get(level, level)
    parts.append(f"Educational stage: {stage_name}")
    if track.strip():
        parts.append(f"Academic track: {track.strip()}")
    if major.strip():
        parts.append(f"University major / specialization: {major.strip()}")
    return "\n".join(parts)


def _subject_teaching_note(subject: str, subject_label: str, level: str) -> str:
    key = subject.strip().lower()
    if key == "math" or "رياضيات" in subject_label:
        return (
            "Focus on crystal-clear numbered step-by-step math derivation. For each step, put clean "
            "equations/expressions in 'expression' (Unicode symbols like ×, ÷, =, ², √) and clear "
            "Modern Standard Arabic explanation in 'explanation_sd'."
        )
    if key == "english" or "إنجليز" in subject_label or "انجليز" in subject_label:
        return (
            "Focus on teaching English clearly to an Arabic speaker. Include practical spoken English "
            "examples in 'english_phrases' (3-5 everyday sentences/words with Arabic meaning and easy "
            "pronunciation guide), plus clear grammar/usage breakdown in 'steps'."
        )
    if key in {"science", "physics", "chemistry", "biology"} or any(
        w in subject_label for w in ("فيزياء", "كيمياء", "أحياء", "احياء", "علوم", "طب", "صيدلة")
    ):
        return (
            "Break the scientific concept, laws, formulas, or mechanisms into intuitive numbered steps "
            "with real-life examples in Modern Standard Arabic. Put formulas/reactions in 'expression'."
        )
    if key in {"coding", "cs", "software", "ai", "cybersecurity"} or any(
        w in subject_label for w in ("برمج", "حاسوب", "ذكاء اصطناعي", "أمن", "تقنية")
    ):
        return (
            "Teach logic and algorithms step by step with clean commented code snippets in 'expression' "
            "and thorough Arabic explanations."
        )
    if level == "beginner":
        return (
            "Explain gently and simply for an elementary school student using fun, concrete everyday "
            "examples and short clear steps in Modern Standard Arabic."
        )
    if level == "advanced":
        return (
            "Explain with university-level academic rigor, exact scientific terminology (include key "
            "English terms in 'english_phrases'), structured principles, and applied examples."
        )
    return "Explain clearly step by step with practical analogies and exam-ready notes in Modern Standard Arabic."


def _build_fallback_flashcards(
    *, subject_label: str, topic: str, count: int
) -> list[dict[str, Any]]:
    label = subject_label or topic or "المادة الدراسية"
    clean_topic = topic.strip() or label
    templates = [
        (
            f"ما الفكرة الأساسية لموضوع «{clean_topic}»؟",
            f"يُركّز موضوع «{clean_topic}» في مادة {label} على فهم المبدأ الرئيسي وتطبيقه بخطوات منظمة.",
            "ابدأ دائماً بتعريف المفهوم بجملة واحدة واضحة.",
        ),
        (
            f"ما أبرز القواعد أو الخطوات المرتبطة بـ «{clean_topic}»؟",
            "تحديد المعطيات، اختيار القانون أو القاعدة المناسبة، ثم التطبيق والتحقق من صحة النتيجة.",
            "رتّب الخطوات بالتسلسل لتسهيل استرجاعها في الاختبار.",
        ),
        (
            f"كيف تربط «{clean_topic}» بأمثلة عملية من الواقع؟",
            f"فكّر في تطبيق يومي يظهر فيه أثر {label} لتثبيت المعنى بدلاً من الحفظ المجرد.",
            "الربط بمثال بصري يضاعف سرعة التذكّر.",
        ),
        (
            f"ما الخطأ الأكثر شيوعاً عند دراسة «{clean_topic}»؟",
            "القفز إلى النتيجة النهائية دون مراجعة الشروط الأساسية أو إشارات/تفاصيل السؤال.",
            "توقّف ثانيتين لقراءة المطلوب بدقة قبل الحل.",
        ),
        (
            f"كيف تتحقق من صحة إجابتك في مسائل «{clean_topic}»؟",
            "أعد التعويض بالنتيجة أو راجع منطق الخطوة الأخيرة وقارنها بالمطلوب الأصلي في السؤال.",
            "المراجعة السريعة تكتشف أغلب أخطاء الاستعجال.",
        ),
        (
            f"اذكر ملخصاً سريعاً للمصطلح المحوري في «{clean_topic}».",
            f"احفظ الكلمة المفتاحية، معناها الدقيق في {label}، وحالة استخدام واحدة على الأقل.",
            "اكتب المصطلح بصوت مرتفع مرة واحدة لتثبيته.",
        ),
        (
            f"متى تحتاج لتطبيق مهارة «{clean_topic}» في الامتحان؟",
            "عندما يتضمن السؤال مقارنة أو تفسيراً أو مسألة متعددة الخطوات ضمن هذا المحور.",
            "ابحث عن الكلمات المفتاحية داخل نص السؤال.",
        ),
        (
            f"ما أفضل طريقة لمراجعة «{clean_topic}» قبل الاختبار؟",
            "حل مسألتين متنوعتين ثم إعادة قلب البطاقات التي علّمتها بأنها تحتاج مراجعة.",
            "المراجعة المتباعدة أقوى من القراءة الطويلة المتواصلة.",
        ),
    ]
    cards: list[dict[str, Any]] = []
    for idx in range(1, count + 1):
        front, back, tip = templates[(idx - 1) % len(templates)]
        if idx > len(templates):
            front = f"مراجعة إضافية ({idx}): {front}"
        cards.append(
            {
                "id": idx,
                "front_ar": front,
                "expression": "",
                "back_ar": back,
                "tip_ar": tip,
            }
        )
    return cards


def _build_fallback_quiz(
    *, subject_label: str, topic: str, count: int
) -> list[dict[str, Any]]:
    label = subject_label or topic or "المادة الدراسية"
    clean_topic = topic.strip() or label
    bank = [
        (
            "mcq",
            "الفهم الأساسي",
            f"ما الخطوة الأولى الصحيحة عند دراسة أو حل مسألة حول «{clean_topic}»؟",
            ["قراءة المطلوب وتحديد المعطيات", "تخمين النتيجة مباشرة", "تجاهل شروط المسألة", "ترك السؤال فارغاً"],
            0,
            "تحديد المعطيات والمطلوب بوضوح يمنع الأخطاء في بقية الخطوات.",
        ),
        (
            "tf",
            "التحقق والمراجعة",
            f"في مادة {label}، يساعد التحقق من النتيجة النهائية على اكتشاف أخطاء الحساب أو التفسير.",
            ["صحيح", "خطأ"],
            0,
            "المراجعة السريعة للخطوة الأخيرة تثبّت صحة الحل.",
        ),
        (
            "mcq",
            "منهجية الحل",
            f"أي الأساليب التالية هو الأفضل لفهم «{clean_topic}» بعمق؟",
            ["الفهم المتدرج مع أمثلة تطبيقية", "الحفظ السريع دون فهم", "إهمال التدريب العملي", "الاكتفاء بقراءة العنوان"],
            0,
            "الربط بين القاعدة والتطبيق العملي يضمن استيعاباً طويل الأمد.",
        ),
        (
            "tf",
            "تثبيت المفاهيم",
            f"الاعتماد على أمثلة متنوعة في «{clean_topic}» يقلل من احتمالية الخلط بين القواعد المتشابهة.",
            ["صحيح", "خطأ"],
            0,
            "تنوّع الأمثلة يدرّب الطالب على تمييز متى تُستخدم كل قاعدة.",
        ),
        (
            "mcq",
            "الاستعداد للاختبار",
            "عند مواجهة سؤال صعب مرتبط بهذا الموضوع في الامتحان، ماذا تفعل أولاً؟",
            ["تقسيم السؤال إلى أجزاء صغيرة", "الانسحاب من الإجابة", "نسخ سؤال آخر", "تغيير موضوع المادة"],
            0,
            "تجزئة المسألة المعقّدة إلى خطوات بسيطة يسهّل الوصول إلى الحل الصحيح.",
        ),
    ]
    questions: list[dict[str, Any]] = []
    for idx in range(1, count + 1):
        q_type, tag, q_ar, opts, correct_idx, expl = bank[(idx - 1) % len(bank)]
        prefix = f"(سؤال {idx}) " if idx > len(bank) else ""
        questions.append(
            {
                "id": idx,
                "type": q_type,
                "skill_tag": tag,
                "question_ar": f"{prefix}{q_ar}",
                "expression": "",
                "options": opts,
                "correct_index": correct_idx,
                "explanation_ar": expl,
            }
        )
    return questions


def _normalize_quiz_question(idx: int, raw: Any) -> dict[str, Any]:
    item = raw if isinstance(raw, dict) else {}
    q_type = str(item.get("type") or "mcq").strip().lower()
    if q_type not in {"mcq", "tf"}:
        q_type = "mcq"
    raw_opts = [
        _polish_ar_text(opt) if not isinstance(opt, str) else opt.strip()
        for opt in (item.get("options") or [])
        if str(opt or "").strip()
    ]
    if q_type == "tf":
        options = raw_opts[:2] if len(raw_opts) >= 2 else ["صحيح", "خطأ"]
    else:
        options = raw_opts[:4]
        while len(options) < 2:
            options.append(f"خيار {len(options) + 1}")
    try:
        correct_idx = int(item.get("correct_index", 0))
    except (TypeError, ValueError):
        correct_idx = 0
    correct_idx = max(0, min(correct_idx, len(options) - 1))
    return {
        "id": int(item.get("id") or idx),
        "type": q_type,
        "skill_tag": _polish_ar_text(item.get("skill_tag")) or "المفهوم الأساسي",
        "question_ar": _polish_ar_text(item.get("question_ar")) or f"سؤال رقم {idx}",
        "expression": str(item.get("expression") or "").strip(),
        "options": options,
        "correct_index": correct_idx,
        "explanation_ar": _polish_ar_text(item.get("explanation_ar"))
        or "راجع خطوات الشرح الأساسية لتثبيت الفكرة.",
    }


@router.post("/rag/upload")
async def upload_rag_study_document(
    file: UploadFile = File(...),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Uploads any file format up to 100MB, extracts text, chunks it, and stores a persistent per-user RAG index."""
    import tempfile
    from pathlib import Path, PurePath

    filename = file.filename or "study_document.txt"
    suffix = PurePath(filename).suffix.lower() or ".bin"
    total_size = 0
    tmp_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as tmp:
            tmp_path = Path(tmp.name)
            while True:
                chunk = await file.read(_RAG_UPLOAD_CHUNK_BYTES)
                if not chunk:
                    break
                total_size += len(chunk)
                if total_size > _MAX_RAG_FILE_BYTES:
                    raise HTTPException(
                        status_code=413,
                        detail="حجم الملف يتجاوز الحد المسموح به (100 ميجابايت).",
                    )
                tmp.write(chunk)
        if total_size == 0:
            raise HTTPException(status_code=400, detail="الملف المرفوع فارغ.")

        file_format, extracted_text = await rag_store.extract_text_for_rag(
            filename,
            file_path=tmp_path,
        )
        meta = rag_store.save_rag_document(
            user_id=str(user.get("id") or "guest"),
            filename=filename,
            file_format=file_format,
            extracted_text=extracted_text,
        )
        return {"document": meta}
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=422,
            detail=f"تعذر قراءة أو فهرسة هذا الملف ({filename}): {type(exc).__name__}",
        ) from exc
    finally:
        if tmp_path is not None:
            try:
                tmp_path.unlink(missing_ok=True)
            except OSError:
                pass


@router.get("/rag/documents")
def list_rag_study_documents(
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Lists all uploaded RAG study documents for the current user."""
    docs = rag_store.list_rag_documents(str(user.get("id") or "guest"))
    return {"documents": docs}


@router.delete("/rag/documents/{doc_id}")
def delete_rag_study_document(
    doc_id: str,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    deleted = rag_store.delete_rag_document(str(user.get("id") or "guest"), doc_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="المستند غير موجود.")
    return {"deleted": True, "doc_id": doc_id}


@router.post("/lesson")
async def generate_tutor_lesson(
    request: TutorLessonRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Generates a lesson in fluent Modern Standard Arabic supporting all explanation modes & RAG."""
    label = request.subject_label.strip() or request.subject
    subject_note = _subject_teaching_note(request.subject, label, request.level)
    style_note = _EXPLAIN_STYLE_INSTRUCTIONS[request.explain_style]
    context_summary = _resolve_context_summary(
        subject=request.subject,
        subject_label=label,
        stage=request.stage,
        track=request.track,
        major=request.major,
        level=request.level,
    )
    rag_meta, rag_chunks, rag_context = rag_store.retrieve_rag_context(
        user_id=str(user.get("id") or "guest"),
        doc_id=request.rag_doc_id,
        query=request.topic,
        top_k=6,
    )
    rag_block = (
        "\n\n=== RETRIEVED STUDY FILE EXCERPTS (RAG — base your explanation directly on these facts and cite page/section labels) ===\n"
        f"{rag_context}\n=== END EXCERPTS ==="
        if rag_context
        else ""
    )

    system = (
        "You are an expert, patient Private Tutor ('الأستاذ توبي الخصوصي'). "
        "Teach ENTIRELY in fluent, eloquent Modern Standard Arabic (اللغة العربية الفصحى السليمة والمبسطة). "
        "Never use any regional or colloquial dialect (no Sudanese 'يا زول/هسه/شنو/داير/طوالي', "
        "no Egyptian 'عايز/إزاي', no Gulf slang). Write clean Arabic step headings.\n"
        f"{subject_note}\n"
        f"{style_note}\n"
        "If retrieved RAG study file excerpts are provided, ground the lesson accurately in those excerpts.\n"
        "Return strict JSON matching the schema: title_ar, intro_sd, steps (array of 3-6 steps), "
        "english_phrases (3-5 items for English lessons, or 1-3 key terms for other subjects), "
        "practice_question, hint_sd, correct_answer."
    )
    properties = {
        "title_ar": {"type": "string"},
        "intro_sd": {"type": "string"},
        "steps": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "step_number": {"type": "integer"},
                    "heading": {"type": "string"},
                    "expression": {"type": "string"},
                    "explanation_sd": {"type": "string"},
                },
                "required": ["step_number", "heading", "expression", "explanation_sd"],
                "additionalProperties": False,
            },
        },
        "english_phrases": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "english": {"type": "string"},
                    "arabic_meaning": {"type": "string"},
                    "pronunciation_hint": {"type": "string"},
                },
                "required": ["english", "arabic_meaning", "pronunciation_hint"],
                "additionalProperties": False,
            },
        },
        "practice_question": {"type": "string"},
        "hint_sd": {"type": "string"},
        "correct_answer": {"type": "string"},
    }
    plan = await _structured_llm_json(
        system=system,
        user_content=(
            f"{context_summary}\n"
            f"Requested style: {request.explain_style}\n"
            f"Lesson / Problem request: {request.topic}"
            f"{rag_block}"
        ),
        schema_name="tobi_private_tutor_lesson",
        properties=properties,
        required=list(properties.keys()),
        max_tokens=2400 if request.explain_style == "deep" else 2000,
    )
    if isinstance(plan.get("intro_sd"), str):
        plan["intro_sd"] = polish_msa_reply(plan["intro_sd"], "Arabic")
    if isinstance(plan.get("hint_sd"), str):
        plan["hint_sd"] = polish_msa_reply(plan["hint_sd"], "Arabic")
    if isinstance(plan.get("steps"), list):
        for step in plan["steps"]:
            if isinstance(step, dict) and isinstance(step.get("explanation_sd"), str):
                step["explanation_sd"] = polish_msa_reply(
                    step["explanation_sd"], "Arabic"
                )
    return {
        "subject": request.subject,
        "level": request.level,
        "explain_style": request.explain_style,
        "rag_source": rag_meta["filename"] if rag_meta else "",
        "rag_chunks_used": len(rag_chunks),
        **plan,
    }


@router.post("/explain-more")
async def explain_more_detail(
    request: TutorExplainMoreRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Provides a deeper, simpler, example-driven, analogy-based, or concise follow-up explanation."""
    mode_instructions = {
        "simpler": (
            "The student did not fully understand yet. Re-explain in the SIMPLEST possible way "
            "using short sentences, everyday analogies, and zero jargon."
        ),
        "deeper": (
            "Expand with richer academic detail, underlying reasons, nuances, and common mistakes to avoid."
        ),
        "example": (
            "Give 2-3 brand-new, concrete worked examples illustrating this exact idea clearly."
        ),
        "analogy": (
            "Explain using a vivid real-life metaphor/story and compare every part of the metaphor to the concept."
        ),
        "concise": (
            "Distill the concept into 3-4 ultra-short, unforgettable bullet takeaways ('الزبدة')."
        ),
    }[request.mode]

    rag_meta, rag_chunks, rag_context = rag_store.retrieve_rag_context(
        user_id=str(user.get("id") or "guest"),
        doc_id=request.rag_doc_id,
        query=request.target_text,
        top_k=4,
    )
    rag_block = (
        f"\n\nRelevant excerpts from uploaded file ({rag_meta['filename']}):\n{rag_context}"
        if rag_meta and rag_context
        else ""
    )
    label = request.subject_label.strip() or request.subject
    system = (
        "You are a warm, patient Private Tutor helping a student who clicked 'Explain More'. "
        "Respond ENTIRELY in fluent, crystal-clear Modern Standard Arabic (no regional slang). "
        f"{mode_instructions}\n"
        "Return strict JSON matching the schema: title_ar, explanation_ar, key_points (3-5 short bullets), "
        "extra_example."
    )
    properties = {
        "title_ar": {"type": "string"},
        "explanation_ar": {"type": "string"},
        "key_points": {"type": "array", "items": {"type": "string"}},
        "extra_example": {"type": "string"},
    }
    raw: dict[str, Any] = {}
    try:
        raw = await _structured_llm_json(
            system=system,
            user_content=(
                f"Subject: {label}\n"
                f"Level: {request.level}\n"
                f"Concept / Question / Card to explain further: {request.target_text}\n"
                f"Previous explanation (if any): {request.current_explanation}"
                f"{rag_block}"
            ),
            schema_name="tobi_tutor_explain_more",
            properties=properties,
            required=["title_ar", "explanation_ar", "key_points", "extra_example"],
            max_tokens=1400,
        )
    except Exception:
        raw = {}

    explanation_ar = _polish_ar_text(raw.get("explanation_ar"))
    if not explanation_ar:
        fallback_snippet = (
            rag_chunks[0]["text"][:320]
            if rag_chunks
            else request.current_explanation.strip() or request.target_text.strip()
        )
        explanation_ar = (
            f"إليك توضيحاً إضافياً حول «{request.target_text[:90]}»:\n"
            f"الفكرة الجوهرية هي تفكيك المفهوم إلى جزءٍ سهل ومباشر: {fallback_snippet}"
        )
    key_points = [
        _polish_ar_text(p)
        for p in (raw.get("key_points") or [])
        if str(p or "").strip()
    ]
    if not key_points:
        key_points = [
            f"ركّز أولاً على الفكرة الأساسية في «{label}» دون حفظ التفاصيل الثانوية قبل فهمها.",
            "طبّق المفهوم على مثال واحد صغير بيدك لتثبيت الصورة الذهنية.",
            "قارن بين النتيجة التي تتوقعها والنتيجة الفعلية للتحقق من الفهم.",
        ]
    return {
        "mode": request.mode,
        "title_ar": _polish_ar_text(raw.get("title_ar")) or "شرح وتوضيح إضافي",
        "explanation_ar": explanation_ar,
        "key_points": key_points,
        "extra_example": _polish_ar_text(raw.get("extra_example")),
        "rag_source": rag_meta["filename"] if rag_meta else "",
    }


@router.post("/check")
async def check_tutor_answer(
    request: TutorCheckRequest,
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Evaluates a student's answer with encouraging Modern Standard Arabic tutor feedback."""
    system = (
        "You are an encouraging Private Tutor grading a student's practice answer. "
        "Determine whether 'student_answer' is mathematically/conceptually equivalent to 'correct_answer'. "
        "Set is_correct=true if right, false if wrong. Give warm, motivating feedback in fluent "
        "Modern Standard Arabic ('أحسنت! إجابتك صحيحة تماماً' or 'لا بأس، حاول مرة أخرى...') "
        "explaining clearly without any regional colloquial slang."
    )
    properties = {
        "is_correct": {"type": "boolean"},
        "feedback_sd": {"type": "string"},
    }
    grade = await _structured_llm_json(
        system=system,
        user_content=(
            f"Subject: {request.subject}\n"
            f"Question: {request.question}\n"
            f"Expected answer: {request.correct_answer}\n"
            f"Student answer: {request.student_answer}"
        ),
        schema_name="tobi_tutor_grade",
        properties=properties,
        required=["is_correct", "feedback_sd"],
        max_tokens=500,
    )
    if isinstance(grade.get("feedback_sd"), str):
        grade["feedback_sd"] = polish_msa_reply(grade["feedback_sd"], "Arabic")
    return grade


@router.post("/quiz")
async def generate_tutor_quiz(
    request: TutorQuizRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Generates an interactive MCQ and True/False quiz in fluent Modern Standard Arabic (RAG-ready)."""
    context_block = (
        f"\nExplained lesson context:\n{request.lesson_context.strip()}"
        if request.lesson_context.strip()
        else ""
    )
    rag_meta, rag_chunks, rag_context = rag_store.retrieve_rag_context(
        user_id=str(user.get("id") or "guest"),
        doc_id=request.rag_doc_id,
        query=request.topic,
        top_k=min(10, max(6, request.question_count // 2 + 2)),
        spread_for_exam=True,
    )
    rag_block = (
        "\n\n=== RETRIEVED STUDY FILE EXCERPTS (RAG — create exam questions DIRECTLY from these excerpts and cite section/page in skill_tag) ===\n"
        f"{rag_context}\n=== END EXCERPTS ==="
        if rag_context
        else ""
    )
    system = (
        "You are an expert Private Tutor creating an interactive assessment exam/quiz in fluent, clear "
        "Modern Standard Arabic (اللغة العربية الفصحى السليمة). Never use regional slang.\n"
        f"Generate exactly {request.question_count} diverse questions mixing multiple choice ('mcq', "
        "4 distinct options) and true/false ('tf', exactly 2 options: ['صحيح', 'خطأ']).\n"
        "Each question must include: id (1..N), type ('mcq' or 'tf'), skill_tag (short Arabic topic tag "
        "for weakness reporting), question_ar, expression (optional formula/code or empty string ''), "
        "options, correct_index (0-based integer), and explanation_ar."
        + (
            "\nIMPORTANT: Base EVERY question strictly on the retrieved RAG study file excerpts below."
            if rag_context
            else ""
        )
    )
    properties = {
        "title_ar": {"type": "string"},
        "questions": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "id": {"type": "integer"},
                    "type": {"type": "string"},
                    "skill_tag": {"type": "string"},
                    "question_ar": {"type": "string"},
                    "expression": {"type": "string"},
                    "options": {"type": "array", "items": {"type": "string"}},
                    "correct_index": {"type": "integer"},
                    "explanation_ar": {"type": "string"},
                },
                "required": [
                    "id",
                    "type",
                    "skill_tag",
                    "question_ar",
                    "expression",
                    "options",
                    "correct_index",
                    "explanation_ar",
                ],
                "additionalProperties": False,
            },
        },
    }
    label = request.subject_label.strip() or request.subject
    context_summary = _resolve_context_summary(
        subject=request.subject,
        subject_label=label,
        stage=request.stage,
        track=request.track,
        major=request.major,
        level=request.level,
    )
    raw_quiz: dict[str, Any] = {}
    try:
        raw_quiz = await _structured_llm_json(
            system=system,
            user_content=(
                f"{context_summary}\n"
                f"Topic: {request.topic}"
                f"{context_block}"
                f"{rag_block}"
            ),
            schema_name="tobi_tutor_quiz",
            properties=properties,
            required=["title_ar", "questions"],
            max_tokens=3600 if request.question_count >= 12 else 2600,
        )
    except Exception:
        raw_quiz = {}
    raw_questions = raw_quiz.get("questions") if isinstance(raw_quiz, dict) else []
    questions = [
        _normalize_quiz_question(idx, q)
        for idx, q in enumerate((raw_questions or [])[: request.question_count], 1)
    ]
    if not questions and rag_meta and rag_chunks:
        questions = rag_store.build_rag_fallback_quiz(
            filename=rag_meta["filename"],
            chunks=rag_chunks,
            count=request.question_count,
        )
    if not questions:
        questions = _build_fallback_quiz(
            subject_label=label,
            topic=request.topic,
            count=request.question_count,
        )
    default_title = (
        f"امتحان من ملف «{rag_meta['filename']}» ({len(questions)} أسئلة)"
        if rag_meta
        else f"اختبار تفاعلي ({len(questions)} أسئلة): {request.topic[:55]}"
    )
    return {
        "subject": request.subject,
        "level": request.level,
        "rag_source": rag_meta["filename"] if rag_meta else "",
        "rag_chunks_used": len(rag_chunks),
        "title_ar": _polish_ar_text(raw_quiz.get("title_ar")) or default_title,
        "questions": questions,
    }


@router.post("/quiz/evaluate")
def evaluate_tutor_quiz(
    request: TutorQuizEvaluateRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Grades a completed quiz, saves missed questions into Mistake Vault, updates XP/Streak."""
    total = len(request.questions)
    correct_count = 0
    skill_stats: dict[str, dict[str, int]] = {}
    results: list[dict[str, Any]] = []
    uid = str(user.get("id") or "")

    from .features import record_study_progress, save_mistake_entry

    for q in request.questions:
        tag = _polish_ar_text(q.skill_tag) or "المفهوم الأساسي"
        stats = skill_stats.setdefault(tag, {"total": 0, "correct": 0})
        stats["total"] += 1
        is_right = 0 <= q.selected_index == q.correct_index and q.selected_index < len(q.options)
        exp_clean = _polish_ar_text(q.explanation_ar)
        if is_right:
            correct_count += 1
            stats["correct"] += 1
        elif uid and q.question_text_or_ar if hasattr(q, "question_text_or_ar") else (uid and q.question_ar):
            try:
                save_mistake_entry(
                    uid,
                    subject=request.subject,
                    skill_tag=tag,
                    question_text=q.question_ar,
                    options=list(q.options),
                    correct_index=q.correct_index,
                    selected_index=q.selected_index,
                    explanation_text=exp_clean,
                )
            except Exception:
                pass
        results.append(
            {
                "id": q.id,
                "skill_tag": tag,
                "is_correct": is_right,
                "selected_index": q.selected_index,
                "correct_index": q.correct_index,
                "explanation_ar": exp_clean,
            }
        )

    score_percent = round((correct_count / total) * 100) if total else 0
    study_stats: dict[str, Any] | None = None
    if uid:
        try:
            xp_earned = 25 + correct_count * 10
            study_stats = record_study_progress(
                uid, xp_gain=xp_earned, quizzes_taken=1
            )
        except Exception:
            study_stats = None
    weak_skills: list[str] = []
    strong_skills: list[str] = []
    for tag, stat in skill_stats.items():
        if stat["correct"] < stat["total"]:
            weak_skills.append(tag)
        else:
            strong_skills.append(tag)

    if score_percent >= 85:
        tier_ar = "ممتاز واستيعاب متقن"
    elif score_percent >= 70:
        tier_ar = "جيد جداً وتقدّم واضح"
    elif score_percent >= 50:
        tier_ar = "جيد ويحتاج إلى تثبيت إضافي"
    else:
        tier_ar = "يحتاج إلى مراجعة مركّزة للدرس"

    if weak_skills:
        advice_ar = (
            f"حققت {correct_count} من أصل {total} ({score_percent}%). "
            f"تحتاج المهارات التالية إلى مزيد من التمرين والمراجعة: {'، '.join(weak_skills)}. "
            "راجع الشروح التفصيلية أسفل الأسئلة التي أخطأت فيها ثم أعد المحاولة."
        )
    else:
        advice_ar = (
            f"أداء رائع! حققت الدرجة الكاملة {correct_count} من {total} ({score_percent}%). "
            "أنت جاهز للانتقال إلى المستوى الأعلى أو تجربة بطاقات الاستذكار السريعة."
        )

    return {
        "title_ar": request.title_ar,
        "total_questions": total,
        "correct_count": correct_count,
        "score_percent": score_percent,
        "performance_label": tier_ar,
        "strong_skills": strong_skills,
        "weak_skills": weak_skills,
        "advice_ar": advice_ar,
        "results": results,
        "study_stats": study_stats,
    }


@router.post("/flashcards")
async def generate_tutor_flashcards(
    request: TutorFlashcardsRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Generates flip-style study flashcards in fluent Modern Standard Arabic (RAG-ready)."""
    context_block = (
        f"\nExplained lesson context:\n{request.lesson_context.strip()}"
        if request.lesson_context.strip()
        else ""
    )
    rag_meta, rag_chunks, rag_context = rag_store.retrieve_rag_context(
        user_id=str(user.get("id") or "guest"),
        doc_id=request.rag_doc_id,
        query=request.topic,
        top_k=min(10, max(6, request.card_count)),
        spread_for_exam=True,
    )
    rag_block = (
        "\n\n=== RETRIEVED STUDY FILE EXCERPTS (RAG — generate flashcards strictly from these facts) ===\n"
        f"{rag_context}\n=== END EXCERPTS ==="
        if rag_context
        else ""
    )
    system = (
        "You are an expert Private Tutor generating concise, high-retention study flashcards in fluent "
        "Modern Standard Arabic (اللغة العربية الفصحى السليمة). Never use regional slang.\n"
        f"Create exactly {request.card_count} flashcards. Each card must contain: id (1..N), "
        "front_ar (clear question, rule name, or prompt), expression (optional short equation/English phrase "
        "or empty string ''), back_ar (crisp memorable answer), and tip_ar (short memory hook)."
        + (
            "\nIMPORTANT: Derive every flashcard directly from the retrieved RAG study file excerpts below."
            if rag_context
            else ""
        )
    )
    properties = {
        "title_ar": {"type": "string"},
        "cards": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "id": {"type": "integer"},
                    "front_ar": {"type": "string"},
                    "expression": {"type": "string"},
                    "back_ar": {"type": "string"},
                    "tip_ar": {"type": "string"},
                },
                "required": ["id", "front_ar", "expression", "back_ar", "tip_ar"],
                "additionalProperties": False,
            },
        },
    }
    label = request.subject_label.strip() or request.subject
    context_summary = _resolve_context_summary(
        subject=request.subject,
        subject_label=label,
        stage=request.stage,
        track=request.track,
        major=request.major,
        level=request.level,
    )
    raw_deck: dict[str, Any] = {}
    try:
        raw_deck = await _structured_llm_json(
            system=system,
            user_content=(
                f"{context_summary}\n"
                f"Topic: {request.topic}"
                f"{context_block}"
                f"{rag_block}"
            ),
            schema_name="tobi_tutor_flashcards",
            properties=properties,
            required=["title_ar", "cards"],
            max_tokens=2800 if request.card_count >= 10 else 2200,
        )
    except Exception:
        raw_deck = {}
    raw_cards = raw_deck.get("cards") if isinstance(raw_deck, dict) else []
    cards: list[dict[str, Any]] = []
    for idx, card in enumerate((raw_cards or [])[: request.card_count], 1):
        if not isinstance(card, dict):
            continue
        cards.append(
            {
                "id": int(card.get("id") or idx),
                "front_ar": _polish_ar_text(card.get("front_ar")) or f"بطاقة مراجعة {idx}",
                "expression": str(card.get("expression") or "").strip(),
                "back_ar": _polish_ar_text(card.get("back_ar")) or "راجع خلاصة القاعدة.",
                "tip_ar": _polish_ar_text(card.get("tip_ar")) or "ربط المفهوم بمثال تطبيقي يثبّت الفهم.",
            }
        )
    if not cards and rag_meta and rag_chunks:
        cards = rag_store.build_rag_fallback_flashcards(
            filename=rag_meta["filename"],
            chunks=rag_chunks,
            count=request.card_count,
        )
    if not cards:
        cards = _build_fallback_flashcards(
            subject_label=label,
            topic=request.topic,
            count=request.card_count,
        )
    default_title = (
        f"بطاقات من ملف «{rag_meta['filename']}» ({len(cards)} بطاقة)"
        if rag_meta
        else f"بطاقات استذكار ({len(cards)} بطاقة): {request.topic[:55]}"
    )
    return {
        "subject": request.subject,
        "level": request.level,
        "rag_source": rag_meta["filename"] if rag_meta else "",
        "rag_chunks_used": len(rag_chunks),
        "title_ar": _polish_ar_text(raw_deck.get("title_ar")) or default_title,
        "cards": cards,
    }
