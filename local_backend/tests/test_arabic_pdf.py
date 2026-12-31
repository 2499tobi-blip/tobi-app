from __future__ import annotations

import io

from pypdf import PdfReader

from local_backend.app.arabic_pdf import (
    bundled_arabic_font_path,
    render_structured_pdf_bytes,
    render_text_to_pdf_bytes,
    shape_arabic_for_render,
)


def test_bundled_font_and_rtl_bidi_ordering() -> None:
    font_path = bundled_arabic_font_path()
    assert font_path is not None and font_path.is_file()
    assert font_path.name == "IBMPlexSansArabic-Regular.ttf"

    # When an Arabic sentence begins with an English term, base_dir="R" keeps
    # the English word at the visual right (sentence start) rather than moving it left.
    visual = shape_arabic_for_render("Flutter يسهل بناء التطبيقات", base_dir="R")
    assert visual.endswith("Flutter")

    # Emojis and keycap digits are cleanly mapped or stripped without leaving variation selectors.
    cleaned = shape_arabic_for_render("✅ تم الحفظ بنجاح 1️⃣ 🎉")
    assert "\ufe0f" not in cleaned
    assert "\u20e3" not in cleaned
    assert "🎉" not in cleaned
    assert "✓" in cleaned
    assert ".1" in cleaned


def test_structured_pdf_renders_rich_markdown_tables_code_and_multipage() -> None:
    long_body = "\n".join(
        [
            "## نظرة عامة على التصميم",
            "هذا شرح واضح يدعم **النص العريض** و`الكود المضمّن` والروابط مثل [تطبيق توبي](https://tobi.local).",
            "- ✅ دعم كامل لاتجاه النص من اليمين لليسار (RTL).",
            "- ❌ إزالة الرموز المربكة مثل النجمات وعلامات الماركداون الخام.",
            "1. الخطوة الأولى: تحليل النص وتقسيمه بدقة حسب عرض الخط.",
            "2. الخطوة الثانية: تنسيق الجداول والمربعات بشكل أنيق.",
            "الإجابة الصحيحة: 4",
            "تلميح الحفظ: القسمة تعاكس الضرب.",
            "> تنبيه مهم: تأكد من وضوح المعادلات والنتائج قبل التصدير.",
            "---",
            "| المكون | الوظيفة | الحالة |",
            "| --- | --- | --- |",
            "| Flutter | واجهة المستخدم | ممتاز |",
            "| FastAPI | الخادم الخلفي | نشط |",
            "```python",
            "def greet(name):",
            "    return f'Hello {name}'",
            "```",
            *[f"فقرة إضافية رقم {i}: اختبار امتداد المحتوى العربي عبر أكثر من صفحة بوضوح تام." for i in range(1, 45)],
        ]
    )

    pdf_bytes = render_structured_pdf_bytes(
        title="تقرير شامل لتجربة تصدير ملفات PDF العربية والمنسّقة في تطبيق توبي الذكي",
        subtitle="تطبيق توبي الرسمي • TOBI AI",
        sections=[
            {
                "heading": "### القسم الأول: المعادلات والتنسيق",
                "expression": "2x + 6 = 14  =>  x = 4",
                "body": long_body,
            },
        ],
    )

    assert pdf_bytes.startswith(b"%PDF-")
    reader = PdfReader(io.BytesIO(pdf_bytes))
    assert len(reader.pages) >= 2
    extracted = "\n".join(page.extract_text() or "" for page in reader.pages)
    assert "TOBI AI" in extracted
    assert "def greet(name):" in extracted
    assert "    return f'Hello {name}'" in extracted
    assert "###" not in extracted
    assert "**" not in extracted


def test_render_text_to_pdf_preserves_arabic_and_english_text() -> None:
    raw = (
        "# تقرير السودان المحدّث\n"
        "- التاريخ: 2026\n"
        "Reviewed Summary Line\n"
    )
    pdf_bytes = render_text_to_pdf_bytes(raw)
    assert pdf_bytes.startswith(b"%PDF-")
    reader = PdfReader(io.BytesIO(pdf_bytes))
    extracted = "\n".join(page.extract_text() or "" for page in reader.pages)
    assert "Reviewed Summary Line" in extracted
    assert "2026" in extracted
