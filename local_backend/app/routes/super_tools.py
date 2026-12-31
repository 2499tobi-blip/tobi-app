from __future__ import annotations

import shutil
import time
from datetime import datetime, timezone
from typing import Any, Literal

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field

from .. import config as app_config
from .. import rag_store
from ..auth import current_user
from ..database import connect
from ..ollama import _structured_llm_json

router = APIRouter(tags=["super-tools-v2"])

_SERVER_STARTED_AT = time.time()


def _resolve_rag_context(user_id: str, doc_ids: list[str], query: str, top_k: int = 5) -> tuple[str, list[dict[str, Any]]]:
    citations: list[dict[str, Any]] = []
    blocks: list[str] = []
    for doc_id in doc_ids[:5]:
        clean_id = (doc_id or "").strip()
        if not clean_id:
            continue
        meta, chunks, formatted = rag_store.retrieve_rag_context(
            user_id=user_id,
            doc_id=clean_id,
            query=query,
            top_k=top_k,
        )
        if not meta or not chunks:
            continue
        fname = str(meta.get("filename") or clean_id)
        for ch in chunks:
            citations.append(
                {
                    "doc_id": clean_id,
                    "filename": fname,
                    "label": str(ch.get("label") or f"مقطع {ch.get('id', 1)}"),
                    "text": str(ch.get("text") or "")[:420],
                }
            )
        if formatted:
            blocks.append(formatted)
    return "\n\n===\n\n".join(blocks), citations


# ---------------------------------------------------------------------
# 1. LIVE SYSTEM STATUS (#42)
# ---------------------------------------------------------------------
@router.get("/status")
def system_status() -> dict[str, Any]:
    db_ok = True
    users_count = 0
    try:
        with connect() as connection:
            row = connection.execute("SELECT COUNT(*) AS cnt FROM users").fetchone()
            users_count = int(row["cnt"]) if row else 0
    except Exception:
        db_ok = False

    disk_free_mb = 0
    try:
        target = app_config.settings.data_dir
        target.mkdir(parents=True, exist_ok=True)
        disk_free_mb = int(shutil.disk_usage(str(target)).free // (1024 * 1024))
    except Exception:
        disk_free_mb = 0

    provider = getattr(app_config.settings, "chat_provider", "ollama") or "ollama"
    if app_config.settings.groq_api_key:
        provider = "groq"
    elif getattr(app_config.settings, "gemini_api_key", None):
        provider = "gemini"

    return {
        "ok": db_ok,
        "api": "online",
        "database": "healthy" if db_ok else "degraded",
        "ai_provider": provider,
        "users_registered": users_count,
        "disk_free_mb": disk_free_mb,
        "uptime_sec": max(0, int(time.time() - _SERVER_STARTED_AT)),
        "version": "2.0.0",
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


# ---------------------------------------------------------------------
# 2. PROMPT ENHANCER (#8)
# ---------------------------------------------------------------------
class EnhancePromptRequest(BaseModel):
    prompt: str = Field(min_length=2, max_length=2000)
    language: Literal["ar", "en"] = "ar"
    style: Literal["detailed", "concise", "academic", "creative"] = "detailed"


@router.post("/chat/enhance-prompt")
async def enhance_prompt(
    payload: EnhancePromptRequest,
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    raw = payload.prompt.strip()
    is_en = payload.language == "en"
    style_hint = {
        "detailed": "clear structure, examples, and step-by-step depth",
        "concise": "short, crisp, bullet-point precision",
        "academic": "formal academic tone, definitions, and structured analysis",
        "creative": "engaging, vivid, and original framing",
    }[payload.style]

    sys_prompt = (
        "You are a senior prompt engineer. Rewrite the user's rough request into ONE "
        f"highly effective prompt with {style_hint}. Return JSON with key 'enhanced' only. "
        f"Write in {'English' if is_en else 'clear Modern Standard Arabic'}."
    )
    try:
        llm = await _structured_llm_json(
            system_prompt=sys_prompt,
            user_prompt=raw,
            max_tokens=420,
        )
        enhanced = str((llm or {}).get("enhanced") or "").strip()
        if enhanced:
            return {"enhanced": enhanced, "source": "llm"}
    except Exception:
        pass

    if is_en:
        fallback = (
            f"Act as an expert advisor. Address this request thoroughly with {style_hint}: "
            f"\"{raw}\". Organize your answer with clear headings, practical examples, "
            "and a brief summary of key takeaways at the end."
        )
    else:
        style_ar = {
            "detailed": "تنظيم واضح مع أمثلة عملية وشرح متدرّج",
            "concise": "إيجاز مباشر في نقاط مرتبة ومركّزة",
            "academic": "أسلوب أكاديمي دقيق مع تعريفات وتحليل منهجي",
            "creative": "صياغة إبداعية جذابة وأفكار مبتكرة",
        }[payload.style]
        fallback = (
            f"تصرّف كخبير متخصص وأجب على الطلب التالي بـ{style_ar}:\n"
            f"«{raw}»\n"
            "قدّم الإجابة بعناوين واضحة، وأمثلة تطبيقية، وملخص سريع لأهم النقاط في النهاية."
        )
    return {"enhanced": fallback, "source": "template"}


# ---------------------------------------------------------------------
# 3. INTERACTIVE MIND MAP GENERATOR (#13)
# ---------------------------------------------------------------------
class MindMapRequest(BaseModel):
    topic: str = Field(min_length=2, max_length=400)
    lesson_context: str = Field(default="", max_length=4000)
    rag_doc_id: str = ""
    language: Literal["ar", "en"] = "ar"


@router.post("/tutor/mindmap")
async def generate_mindmap(
    payload: MindMapRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    topic = payload.topic.strip()
    is_en = payload.language == "en"
    rag_text, _ = _resolve_rag_context(user["id"], [payload.rag_doc_id], topic, top_k=5)
    ctx = (rag_text or payload.lesson_context or "").strip()[:3000]

    sys_prompt = (
        "Build a structured study mind map as strict JSON with keys: "
        "'title' (string), 'root' ({'label': string, 'summary': string, 'children': "
        "[{'label': string, 'summary': string, 'children': [{'label': string, 'summary': string}]}]}). "
        "Include 4-5 main branches with 2-3 sub-nodes each. "
        f"Language: {'English' if is_en else 'Arabic (MSA)'}."
    )
    try:
        llm = await _structured_llm_json(
            system_prompt=sys_prompt,
            user_prompt=f"Topic: {topic}\nContext:\n{ctx}",
            max_tokens=1100,
        )
        if isinstance(llm, dict) and isinstance(llm.get("root"), dict):
            return {
                "title": str(llm.get("title") or topic),
                "root": llm["root"],
                "source": "llm",
            }
    except Exception:
        pass

    if is_en:
        root = {
            "label": topic,
            "summary": "Core concept overview and study branches",
            "children": [
                {
                    "label": "Core Definition",
                    "summary": f"What {topic} means and why it matters.",
                    "children": [
                        {"label": "Key Principle", "summary": "Identify the fundamental rule behind the concept."},
                        {"label": "Scope", "summary": "Where and when this concept applies."},
                    ],
                },
                {
                    "label": "Main Components",
                    "summary": "Break the topic into digestible building blocks.",
                    "children": [
                        {"label": "Inputs / Factors", "summary": "Elements that shape or drive the outcome."},
                        {"label": "Process / Steps", "summary": "How the parts interact in sequence."},
                    ],
                },
                {
                    "label": "Examples & Practice",
                    "summary": "Concrete applications to cement understanding.",
                    "children": [
                        {"label": "Worked Example", "summary": "Trace one simple scenario from start to finish."},
                        {"label": "Edge Cases", "summary": "Watch out for common mistakes and exceptions."},
                    ],
                },
                {
                    "label": "Exam Review",
                    "summary": "Quick self-test checkpoints before exams.",
                    "children": [
                        {"label": "Flashcards", "summary": "Recall definitions without looking at notes."},
                        {"label": "Feynman Check", "summary": "Explain it aloud in 60 seconds."},
                    ],
                },
            ],
        }
    else:
        root = {
            "label": topic,
            "summary": "نظرة شاملة وأفرع رئيسية للمذاكرة المنظمة",
            "children": [
                {
                    "label": "التعريف والأساس",
                    "summary": f"المعنى الجوهري لـ «{topic}» وأهميته.",
                    "children": [
                        {"label": "المبدأ الأساسي", "summary": "القاعدة المحورية التي يرتكز عليها الدرس."},
                        {"label": "نطاق الاستخدام", "summary": "متى وأين نطبّق هذا المفهوم بدقة."},
                    ],
                },
                {
                    "label": "العناصر والمكوّنات",
                    "summary": "تقسيم الفكرة إلى أجزاء يسهل حفظها.",
                    "children": [
                        {"label": "المعطيات والعوامل", "summary": "العناصر المؤثرة في النتيجة."},
                        {"label": "تسلسل الخطوات", "summary": "ترتيب الحل أو التفاعل خطوة بخطوة."},
                    ],
                },
                {
                    "label": "أمثلة وتطبيقات",
                    "summary": "ربط النظرية بمواقف عملية واضحة.",
                    "children": [
                        {"label": "مثال محلول", "summary": "تطبيق كامل يوضح الطريقة الصحيحة."},
                        {"label": "أخطاء شائعة", "summary": "فخاخ الامتحانات وكيفية تجنّبها."},
                    ],
                },
                {
                    "label": "المراجعة النهائية",
                    "summary": "نقاط سريعة للتأكد من إتقان الدرس.",
                    "children": [
                        {"label": "البطاقات الذكية", "summary": "اختبار الاسترجاع النشط دون النظر."},
                        {"label": "اختبار فاينمان", "summary": "اشرح الفكرة بصوتك في دقيقة واحدة."},
                    ],
                },
            ],
        }
    return {"title": topic, "root": root, "source": "template"}


# ---------------------------------------------------------------------
# 4. AI SLIDE DECK MAKER (#25)
# ---------------------------------------------------------------------
class SlideDeckRequest(BaseModel):
    topic: str = Field(min_length=2, max_length=400)
    slide_count: int = Field(default=6, ge=3, le=12)
    lesson_context: str = Field(default="", max_length=4000)
    rag_doc_id: str = ""
    language: Literal["ar", "en"] = "ar"


@router.post("/tutor/slide-deck")
async def generate_slide_deck(
    payload: SlideDeckRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    topic = payload.topic.strip()
    is_en = payload.language == "en"
    rag_text, _ = _resolve_rag_context(user["id"], [payload.rag_doc_id], topic, top_k=5)
    ctx = (rag_text or payload.lesson_context or "").strip()[:3200]
    accents = ["#38BDF8", "#818CF8", "#10B981", "#F59E0B", "#F43F5E", "#14B8A6"]

    sys_prompt = (
        f"Create a clean {payload.slide_count}-slide presentation as strict JSON with keys: "
        "'title' (string), 'slides': list of objects with keys 'title' (string), 'bullets' "
        "(list of 3-4 concise strings), 'speaker_notes' (string). "
        f"Language: {'English' if is_en else 'Arabic (MSA)'}."
    )
    try:
        llm = await _structured_llm_json(
            system_prompt=sys_prompt,
            user_prompt=f"Topic: {topic}\nContext:\n{ctx}",
            max_tokens=1400,
        )
        raw_slides = (llm or {}).get("slides")
        if isinstance(raw_slides, list) and len(raw_slides) >= 2:
            slides = []
            for idx, sl in enumerate(raw_slides[: payload.slide_count]):
                if not isinstance(sl, dict):
                    continue
                slides.append(
                    {
                        "index": idx + 1,
                        "title": str(sl.get("title") or f"{topic} #{idx + 1}"),
                        "bullets": [str(b) for b in (sl.get("bullets") or [])[:5]],
                        "speaker_notes": str(sl.get("speaker_notes") or ""),
                        "accent": accents[idx % len(accents)],
                    }
                )
            if slides:
                return {"title": str(llm.get("title") or topic), "slides": slides, "source": "llm"}
    except Exception:
        pass

    titles = (
        [
            f"Overview: {topic}",
            "Why This Topic Matters",
            "Core Concepts & Structure",
            "Step-by-Step Breakdown",
            "Practical Example",
            "Key Takeaways & Next Steps",
        ]
        if is_en
        else [
            f"مقدمة حول: {topic}",
            "أهمية الموضوع وأهدافه",
            "المفاهيم والعناصر الأساسية",
            "شرح الخطوات الرئيسية",
            "مثال تطبيقي عملي",
            "الخلاصة وأهم التوصيات",
        ]
    )
    slides = []
    for i in range(min(payload.slide_count, len(titles))):
        slides.append(
            {
                "index": i + 1,
                "title": titles[i],
                "bullets": (
                    [
                        f"Main idea #{i + 1} related to {topic}",
                        "Keep sentences brief and scannable for the audience",
                        "Highlight one clear action or takeaway",
                    ]
                    if is_en
                    else [
                        f"الفكرة المحورية رقم {i + 1} في موضوع {topic}",
                        "عرض مختصر ومباشر يسهل متابعته بصرياً",
                        "إبراز مثال أو نقطة عملية قابلة للتطبيق",
                    ]
                ),
                "speaker_notes": (
                    f"Spend 1–2 minutes introducing slide {i + 1} with a short real-world analogy."
                    if is_en
                    else f"خصّص دقيقة إلى دقيقتين لشرح الشريحة {i + 1} مع مثال حي من الواقع."
                ),
                "accent": accents[i % len(accents)],
            }
        )
    return {"title": topic, "slides": slides, "source": "template"}


# ---------------------------------------------------------------------
# 5. FEYNMAN REVERSE-EXPLAIN EVALUATOR (#20)
# ---------------------------------------------------------------------
class FeynmanEvalRequest(BaseModel):
    topic: str = Field(min_length=2, max_length=300)
    explanation: str = Field(min_length=10, max_length=4000)
    language: Literal["ar", "en"] = "ar"


@router.post("/tutor/feynman")
async def evaluate_feynman(
    payload: FeynmanEvalRequest,
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    is_en = payload.language == "en"
    sys_prompt = (
        "You are a supportive professor using the Feynman Technique. Evaluate the student's "
        "explanation of the topic. Return strict JSON with keys: 'score' (int 0-100), "
        "'level' (string), 'strengths' (list of 2-3 strings), 'missing_points' (list of 2-3 strings), "
        "'refined_explanation' (string). "
        f"Language: {'English' if is_en else 'Arabic (MSA)'}."
    )
    try:
        llm = await _structured_llm_json(
            system_prompt=sys_prompt,
            user_prompt=f"Topic: {payload.topic}\nStudent Explanation:\n{payload.explanation}",
            max_tokens=900,
        )
        if isinstance(llm, dict) and "score" in llm:
            return {
                "score": max(0, min(100, int(llm.get("score") or 70))),
                "level": str(llm.get("level") or ("Good" if is_en else "جيد")),
                "strengths": [str(s) for s in (llm.get("strengths") or [])[:4]],
                "missing_points": [str(s) for s in (llm.get("missing_points") or [])[:4]],
                "refined_explanation": str(llm.get("refined_explanation") or ""),
                "source": "llm",
            }
    except Exception:
        pass

    words = len(payload.explanation.split())
    score = min(92, max(45, 45 + words))
    return {
        "score": score,
        "level": (
            ("Strong Start" if score >= 75 else "Developing")
            if is_en
            else ("فهم قوي" if score >= 75 else "يحتاج تعميقاً بسيطاً")
        ),
        "strengths": (
            [
                f"You expressed '{payload.topic}' in your own words.",
                f"Clear effort ({words} words) toward active recall.",
            ]
            if is_en
            else [
                f"عبّرت عن موضوع «{payload.topic}» بأسلوبك الخاص.",
                f"مجهود جيد في الاسترجاع النشط ({words} كلمة).",
            ]
        ),
        "missing_points": (
            [
                "Add one concrete numerical or everyday example.",
                "Clarify the cause-and-effect link between the steps.",
            ]
            if is_en
            else [
                "أضف مثالاً عملياً أو رقمياً محدداً يثبت الفكرة.",
                "وضّح العلاقة السببية بين الخطوة الأولى والنتيجة النهائية.",
            ]
        ),
        "refined_explanation": (
            f"Try summarizing {payload.topic} in 3 simple lines: (1) Definition, (2) Why it works, (3) One clear example."
            if is_en
            else f"جرّب تلخيص «{payload.topic}» في 3 سطور فقط: (1) التعريف المبسط، (2) كيف يعمل، (3) مثال واضح من حياتك."
        ),
        "source": "heuristic",
    }


# ---------------------------------------------------------------------
# 6. A4 CHEAT SHEET BUILDER (#21)
# ---------------------------------------------------------------------
class CheatSheetRequest(BaseModel):
    topic: str = Field(min_length=2, max_length=300)
    lesson_context: str = Field(default="", max_length=4000)
    rag_doc_id: str = ""
    language: Literal["ar", "en"] = "ar"


@router.post("/tutor/cheatsheet")
async def generate_cheatsheet(
    payload: CheatSheetRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    topic = payload.topic.strip()
    is_en = payload.language == "en"
    rag_text, _ = _resolve_rag_context(user["id"], [payload.rag_doc_id], topic, top_k=5)
    ctx = (rag_text or payload.lesson_context or "").strip()[:3000]

    sys_prompt = (
        "Generate a compact one-page A4 exam-night cheat sheet as strict JSON with keys: "
        "'title' (string), 'sections' (list of 4-5 objects with 'heading', 'key_formula', 'bullets' [2-4 strings]). "
        f"Language: {'English' if is_en else 'Arabic (MSA)'}."
    )
    try:
        llm = await _structured_llm_json(
            system_prompt=sys_prompt,
            user_prompt=f"Topic: {topic}\nContext:\n{ctx}",
            max_tokens=1000,
        )
        if isinstance(llm, dict) and isinstance(llm.get("sections"), list) and llm["sections"]:
            return {
                "title": str(llm.get("title") or topic),
                "sections": llm["sections"][:6],
                "source": "llm",
            }
    except Exception:
        pass

    sections = (
        [
            {"heading": "Core Definitions", "key_formula": "", "bullets": [f"Define {topic} in 1 concise sentence.", "Highlight the key variable or rule."]},
            {"heading": "Key Rules & Formulas", "key_formula": "Formula / Pattern", "bullets": ["Check units and conditions before solving.", "Verify boundary or special cases."]},
            {"heading": "Common Exam Traps", "key_formula": "", "bullets": ["Sign errors and unit mismatches.", "Skipping justification steps."]},
            {"heading": "60-Second Checklist", "key_formula": "", "bullets": ["Recall 3 core facts from memory.", "Solve 1 fresh question without notes."]},
        ]
        if is_en
        else [
            {"heading": "التعريفات الجوهرية", "key_formula": "", "bullets": [f"عرّف «{topic}» في جملة واحدة دقيقة.", "ميّز المصطلح الأساسي عن المفاهيم القريبة منه."]},
            {"heading": "القوانين والقواعد الذهبية", "key_formula": "القانون / الصيغة الأساسية", "bullets": ["تحقق من الوحدات والشروط قبل التعويض.", "راجع الحالات الخاصة والنتائج المنطقية."]},
            {"heading": "أخطاء وفخاخ الامتحانات", "key_formula": "", "bullets": ["نسيان الإشارات أو تحويل الوحدات.", "تجاوز خطوات التبرير والكتابة المختصرة."]},
            {"heading": "مراجعة دقيقة واحدة", "key_formula": "", "bullets": ["استرجع 3 نقاط رئيسية دون النظر.", "حل مسألة واحدة كاملة لتثبيت الفهم."]},
        ]
    )
    return {"title": f"{topic} — Cheat Sheet" if is_en else f"ورقة مراجعة سريعة: {topic}", "sections": sections, "source": "template"}


# ---------------------------------------------------------------------
# 7. MULTI-DOC RAG QUERY WITH CITATIONS (#6 & #16)
# ---------------------------------------------------------------------
class MultiRagQueryRequest(BaseModel):
    doc_ids: list[str] = Field(min_length=1, max_length=6)
    query: str = Field(min_length=2, max_length=1000)
    top_k_per_doc: int = Field(default=3, ge=1, le=6)


@router.post("/tutor/rag/query-multi")
def query_multi_rag(
    payload: MultiRagQueryRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    context_text, citations = _resolve_rag_context(
        user["id"],
        payload.doc_ids,
        payload.query,
        top_k=payload.top_k_per_doc,
    )
    return {
        "query": payload.query,
        "doc_count": len({c["doc_id"] for c in citations}),
        "citations": citations,
        "context": context_text,
    }
