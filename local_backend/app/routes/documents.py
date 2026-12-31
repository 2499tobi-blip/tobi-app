from __future__ import annotations

import base64
import csv
import hashlib
import io
import json
import mimetypes
import re
import zipfile
from pathlib import Path, PurePath
from typing import Any

from docx import Document
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import Response
from openpyxl import Workbook, load_workbook
from PIL import Image, UnidentifiedImageError
from pptx import Presentation
from pypdf import PdfReader
from pypdf.errors import PdfReadError

from ..arabic_pdf import render_text_to_pdf_bytes
from ..auth import current_user
from ..config import settings
from ..ollama import generate_document_text
from ..validation import read_upload
from .audio import transcribe_audio_bytes

router = APIRouter(prefix="/documents", tags=["documents"])
_MAX_EXTRACTED_CHARS = 24_000
_MAX_PDF_PAGES = 120
_TEXT_EXTENSIONS = {
    ".txt",
    ".md",
    ".markdown",
    ".csv",
    ".tsv",
    ".json",
    ".jsonl",
    ".xml",
    ".html",
    ".htm",
    ".yaml",
    ".yml",
    ".toml",
    ".ini",
    ".cfg",
    ".conf",
    ".env",
    ".log",
    ".sql",
    ".py",
    ".dart",
    ".js",
    ".ts",
    ".tsx",
    ".jsx",
    ".java",
    ".kt",
    ".swift",
    ".c",
    ".cpp",
    ".h",
    ".cs",
    ".go",
    ".rs",
    ".php",
    ".rb",
    ".sh",
    ".ps1",
    ".bat",
    ".css",
    ".scss",
    ".svg",
    ".rtf",
    ".tex",
    ".srt",
    ".vtt",
}
_IMAGE_EXTENSIONS = {
    ".jpg",
    ".jpeg",
    ".png",
    ".webp",
    ".bmp",
    ".gif",
    ".tif",
    ".tiff",
    ".ico",
}
_AUDIO_EXTENSIONS = {
    ".wav",
    ".mp3",
    ".m4a",
    ".flac",
    ".ogg",
    ".opus",
    ".webm",
    ".weba",
    ".aac",
}


def _read_docx(data: bytes) -> str:
    document = Document(io.BytesIO(data))
    sections = [paragraph.text for paragraph in document.paragraphs if paragraph.text]
    for table in document.tables:
        sections.extend(
            "\t".join(cell.text for cell in row.cells)
            for row in table.rows
        )
    return "\n".join(sections)


def _read_xlsx(data: bytes) -> str:
    workbook = load_workbook(io.BytesIO(data), read_only=True, data_only=True)
    sections: list[str] = []
    try:
        for sheet in workbook.worksheets[:20]:
            sections.append(f"[Sheet: {sheet.title}]")
            for row_number, row in enumerate(
                sheet.iter_rows(values_only=True), start=1
            ):
                if row_number > 1000:
                    sections.append("[Sheet truncated after 1000 rows]")
                    break
                sections.append(
                    "\t".join("" if value is None else str(value) for value in row[:40])
                )
    finally:
        workbook.close()
    return "\n".join(sections)


def _read_pptx(data: bytes | io.BufferedIOBase | str | Path) -> str:
    source = io.BytesIO(data) if isinstance(data, (bytes, bytearray)) else data
    presentation = Presentation(source)
    sections: list[str] = []
    for slide_number, slide in enumerate(presentation.slides, start=1):
        if slide_number > 300:
            break
        slide_lines: list[str] = []
        for shape in slide.shapes:
            if getattr(shape, "has_text_frame", False) and shape.text.strip():
                slide_lines.append(shape.text.strip())
            elif getattr(shape, "has_table", False):
                for row in shape.table.rows:
                    row_text = "\t".join(
                        cell.text.strip() for cell in row.cells if cell.text.strip()
                    )
                    if row_text:
                        slide_lines.append(row_text)
        notes_slide = getattr(slide, "notes_slide", None) if getattr(slide, "has_notes_slide", False) else None
        if notes_slide is not None:
            notes_tf = getattr(notes_slide, "notes_text_frame", None)
            if notes_tf is not None and notes_tf.text.strip():
                slide_lines.append(f"[ملاحظات] {notes_tf.text.strip()}")
        if slide_lines:
            sections.append(f"[Slide {slide_number}]")
            sections.extend(slide_lines)
    return "\n".join(sections)


def _read_pdf(data: bytes) -> str:
    try:
        reader = PdfReader(io.BytesIO(data), strict=False)
        if reader.is_encrypted:
            raise HTTPException(
                status_code=422,
                detail="ملف PDF محمي بكلمة مرور ولا يمكن قراءته.",
            )
        pages_text: list[str] = []
        for idx, page in enumerate(reader.pages[:_MAX_PDF_PAGES], start=1):
            extracted = (page.extract_text() or "").strip()
            if extracted:
                pages_text.append(f"[صفحة {idx}]\n{extracted}")
        joined = "\n\n".join(pages_text).strip()
        if not joined:
            return (
                f"[ملف PDF يضم {len(reader.pages)} صفحة بدون نص رقمي محدد — "
                "يحتمل أنه ممسوح ضوئياً كصور.]"
            )
        return joined
    except HTTPException:
        raise
    except (PdfReadError, ValueError, KeyError, IndexError) as exc:
        raise HTTPException(status_code=422, detail="تعذر فك وقراءة ملف PDF.") from exc


def _read_zip(data: bytes) -> str:
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            infos = archive.infolist()
            lines = [f"[أرشيف ZIP يحتوي على {len(infos)} عنصر]"]
            for info in infos[:120]:
                lines.append(f"- {info.filename} ({info.file_size} bytes)")
            for info in infos[:12]:
                if info.is_dir() or info.file_size == 0 or info.file_size > 60_000:
                    continue
                suffix = PurePath(info.filename).suffix.lower()
                if suffix in _TEXT_EXTENSIONS:
                    raw = archive.read(info.filename)
                    decoded = raw.decode("utf-8-sig", errors="replace").strip()
                    if decoded:
                        lines.append(f"\n--- {info.filename} ---\n{decoded[:2500]}")
            return "\n".join(lines)
    except zipfile.BadZipFile as exc:
        raise HTTPException(status_code=422, detail="ملف ZIP تالف أو غير صالح.") from exc


def _read_image_summary(filename: str, data: bytes) -> str:
    try:
        image = Image.open(io.BytesIO(data))
        return (
            f"[صورة: {filename}]\n"
            f"الصيغة: {image.format or 'غير محددة'}\n"
            f"الأبعاد: {image.width} × {image.height} بكسل\n"
            f"نمط الألوان: {image.mode}\n"
            f"الحجم: {len(data)} بايت"
        )
    except (UnidentifiedImageError, OSError):
        return f"[ملف صورة: {filename} | الحجم: {len(data)} بايت]"


def _decode_text_or_binary_summary(filename: str, data: bytes, extension: str) -> str:
    if b"\x00" not in data[:4096]:
        try:
            decoded = data.decode("utf-8-sig").strip()
            if decoded:
                if extension == ".json":
                    try:
                        parsed = json.loads(decoded)
                        return json.dumps(parsed, ensure_ascii=False, indent=2)
                    except json.JSONDecodeError:
                        pass
                return decoded
        except UnicodeDecodeError:
            pass

    mime = mimetypes.guess_type(filename)[0] or "application/octet-stream"
    digest = hashlib.sha256(data).hexdigest()[:16]
    hex_preview = " ".join(f"{byte:02x}" for byte in data[:24])
    return (
        f"[ملف بصيغة {extension or 'غير معروفة'}]\n"
        f"الاسم: {filename}\n"
        f"النوع (MIME): {mime}\n"
        f"الحجم: {len(data)} بايت\n"
        f"البصمة (SHA-256): {digest}...\n"
        f"أول البايتات: {hex_preview}"
    )


async def _extract_any_file(filename: str, data: bytes, extension: str) -> tuple[str, str]:
    if extension == ".pdf":
        return "pdf", _read_pdf(data)[:_MAX_EXTRACTED_CHARS]
    if extension == ".pdf":
        return render_text_to_pdf_bytes(text), ".pdf", "application/pdf"
    if extension == ".docx":
        text = _read_docx(data).strip()
        return "docx", (text or "[مستند Word فارغ]")[:_MAX_EXTRACTED_CHARS]
    if extension in {".xlsx", ".xlsm"}:
        return "spreadsheet", (_read_xlsx(data).strip() or "[ملف Excel فارغ]")[:_MAX_EXTRACTED_CHARS]
    if extension == ".pptx":
        return "presentation", (_read_pptx(data).strip() or "[عرض PowerPoint فارغ]")[:_MAX_EXTRACTED_CHARS]
    if extension in {".csv", ".tsv"}:
        decoded = data.decode("utf-8-sig", errors="replace")
        delimiter = "\t" if extension == ".tsv" else ","
        rows = list(csv.reader(io.StringIO(decoded), delimiter=delimiter))[:2000]
        text = "\n".join("\t".join(row[:40]) for row in rows).strip()
        return "table", (text or "[جدول فارغ]")[:_MAX_EXTRACTED_CHARS]
    if extension == ".zip":
        return "archive", _read_zip(data)[:_MAX_EXTRACTED_CHARS]
    if extension in _AUDIO_EXTENSIONS:
        try:
            transcribed = await transcribe_audio_bytes(
                data,
                extension=extension,
                filename=filename,
            )
            transcript = (transcribed.get("text") or "").strip()
            body = transcript or "(لم يتم رصد كلام واضح في الملف الصوتي)"
            return "audio", f"[تفريغ ملف صوتي: {filename}]\n{body}"[:_MAX_EXTRACTED_CHARS]
        except HTTPException:
            return "audio", f"[ملف صوتي: {filename} | الحجم: {len(data)} بايت]"
    if extension in _IMAGE_EXTENSIONS:
        return "image", _read_image_summary(filename, data)

    text = _decode_text_or_binary_summary(filename, data, extension)
    kind = "text" if extension in _TEXT_EXTENSIONS else "file"
    return kind, text[:_MAX_EXTRACTED_CHARS]


async def _read_upload(file: UploadFile) -> tuple[str, str, str, int, str]:
    filename = PurePath(file.filename or "file").name or "file"
    data, extension = await read_upload(
        file, allowed_extensions=None, max_bytes=settings.max_pdf_bytes
    )
    kind, text = await _extract_any_file(filename, data, extension)
    return filename, extension, text, len(data), kind


@router.post("/read")
async def read_document(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    filename, extension, text, size_bytes, kind = await _read_upload(file)
    return {
        "filename": filename,
        "format": extension.lstrip(".") or kind,
        "kind": kind,
        "size_bytes": size_bytes,
        "text": text,
    }


@router.post("/ask")
async def ask_document(
    file: UploadFile = File(...),
    question: str = Form(..., min_length=1, max_length=4000),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, str]:
    filename, _, text, _, _ = await _read_upload(file)
    answer = await generate_document_text(question, text, editing=False)
    return {"filename": filename, "answer": answer}


def _build_edited_file(text: str, extension: str) -> tuple[bytes, str, str]:
    if extension in _TEXT_EXTENSIONS - {".csv"}:
        mime = mimetypes.guess_type(f"file{extension}")[0] or "text/plain; charset=utf-8"
        return text.encode("utf-8"), extension, mime
    if extension == ".csv":
        output = io.StringIO(newline="")
        writer = csv.writer(output)
        writer.writerows(line.split("\t") for line in text.splitlines())
        return output.getvalue().encode("utf-8-sig"), extension, "text/csv"
    if extension == ".pdf":
        return render_text_to_pdf_bytes(text), ".pdf", "application/pdf"
    if extension == ".docx":
        document = Document()
        for paragraph in text.splitlines():
            document.add_paragraph(paragraph)
        output = io.BytesIO()
        document.save(output)
        return (
            output.getvalue(),
            extension,
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        )
    if extension == ".xlsx":
        workbook = Workbook()
        sheet = workbook.active
        sheet.title = "Edited"
        for row_number, line in enumerate(text.splitlines(), start=1):
            for column_number, value in enumerate(line.split("\t"), start=1):
                sheet.cell(row=row_number, column=column_number, value=value)
        output = io.BytesIO()
        workbook.save(output)
        return (
            output.getvalue(),
            extension,
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        )
    if extension == ".pptx":
        presentation = Presentation()
        layout = presentation.slide_layouts[6]
        paragraphs = [line for line in text.splitlines() if line.strip()]
        for index in range(0, max(1, len(paragraphs)), 8):
            slide = presentation.slides.add_slide(layout)
            text_box = slide.shapes.add_textbox(
                914400, 457200, 10972800, 5943600
            )
            frame = text_box.text_frame
            frame.text = "\n".join(paragraphs[index : index + 8])
        output = io.BytesIO()
        presentation.save(output)
        return (
            output.getvalue(),
            extension,
            "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        )
    return text.encode("utf-8"), ".txt", "text/plain; charset=utf-8"


@router.post("/edit")
async def edit_document(
    file: UploadFile = File(...),
    instruction: str = Form(..., min_length=1, max_length=2000),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    filename, extension, text, _, _ = await _read_upload(file)
    edited = await generate_document_text(instruction, text, editing=True)
    data, output_extension, media_type = _build_edited_file(edited, extension)
    safe_stem = re.sub(r"[^A-Za-z0-9._-]+", "_", PurePath(filename).stem)[:80] or "document"
    output_name = f"{safe_stem}_edited{output_extension}"
    return Response(
        data,
        media_type=media_type,
        headers={"Content-Disposition": f'attachment; filename="{output_name}"'},
    )


@router.post("/ai-edit-preview")
async def ai_edit_document_preview(
    file: UploadFile = File(...),
    instruction: str = Form(..., min_length=1, max_length=2000),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    filename, extension, text, _, _ = await _read_upload(file)
    edited = await generate_document_text(instruction, text, editing=True)
    data, output_extension, media_type = _build_edited_file(edited, extension)
    safe_stem = re.sub(r"[^A-Za-z0-9._-]+", "_", PurePath(filename).stem)[:80] or "document"
    fmt = output_extension.lstrip(".") or "txt"
    output_name = f"{safe_stem}_edited{output_extension}"
    return {
        "filename": output_name,
        "mime_type": media_type,
        "format": fmt,
        "summary": f"تم تعديل الملف ({filename}) بصيغة {fmt.upper()} حسب طلبك بنجاح، ويمكنك معاينته أو تنزيله الآن.",
        "preview_text": edited[:4000],
        "file_base64": base64.b64encode(data).decode("ascii"),
    }
