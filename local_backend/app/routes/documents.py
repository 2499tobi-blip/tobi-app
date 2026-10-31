from __future__ import annotations

import csv
import io
import re
from pathlib import PurePath
from typing import Any

from docx import Document
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import Response
from openpyxl import Workbook, load_workbook
from pptx import Presentation
from pypdf import PdfReader
from pypdf.errors import PdfReadError

from ..auth import current_user
from ..config import settings
from ..ollama import generate_document_text
from ..validation import read_upload

router = APIRouter(prefix="/documents", tags=["documents"])
_DOCUMENT_TYPES = {".pdf", ".docx", ".txt", ".md", ".csv", ".xlsx", ".pptx"}
_MAX_EXTRACTED_CHARS = 24_000
_MAX_PDF_PAGES = 100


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


def _read_pptx(data: bytes) -> str:
    presentation = Presentation(io.BytesIO(data))
    sections: list[str] = []
    for slide_number, slide in enumerate(presentation.slides[:100], start=1):
        sections.append(f"[Slide {slide_number}]")
        sections.extend(
            shape.text for shape in slide.shapes if getattr(shape, "has_text_frame", False)
            and shape.text.strip()
        )
    return "\n".join(sections)


def _read_pdf(data: bytes) -> str:
    try:
        reader = PdfReader(io.BytesIO(data), strict=True)
        if reader.is_encrypted:
            raise HTTPException(status_code=422, detail="Password-protected PDFs are not supported")
        return "\n".join(page.extract_text() or "" for page in reader.pages[:_MAX_PDF_PAGES])
    except (PdfReadError, ValueError) as exc:
        raise HTTPException(status_code=422, detail="PDF could not be read") from exc


def _extract_text(data: bytes, extension: str) -> str:
    if extension == ".pdf":
        text = _read_pdf(data)
    elif extension == ".docx":
        text = _read_docx(data)
    elif extension == ".xlsx":
        text = _read_xlsx(data)
    elif extension == ".pptx":
        text = _read_pptx(data)
    elif extension == ".csv":
        decoded = data.decode("utf-8-sig", errors="replace")
        rows = list(csv.reader(io.StringIO(decoded)))[:2000]
        text = "\n".join("\t".join(row[:40]) for row in rows)
    else:
        text = data.decode("utf-8-sig", errors="replace")
    text = text.strip()
    if not text:
        raise HTTPException(status_code=422, detail="Document contains no readable text")
    return text[:_MAX_EXTRACTED_CHARS]


async def _read_upload(file: UploadFile) -> tuple[str, str, str]:
    filename = PurePath(file.filename or "").name
    data, extension = await read_upload(
        file, allowed_extensions=_DOCUMENT_TYPES, max_bytes=settings.max_pdf_bytes
    )
    return filename, extension, _extract_text(data, extension)


@router.post("/read")
async def read_document(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    filename, extension, text = await _read_upload(file)
    return {
        "filename": filename,
        "format": extension.lstrip("."),
        "text": text,
    }


@router.post("/ask")
async def ask_document(
    file: UploadFile = File(...),
    question: str = Form(..., min_length=1, max_length=4000),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, str]:
    filename, _, text = await _read_upload(file)
    answer = await generate_document_text(question, text, editing=False)
    return {"filename": filename, "answer": answer}


def _build_edited_file(text: str, extension: str) -> tuple[bytes, str, str]:
    if extension in {".txt", ".md"}:
        return text.encode("utf-8"), extension, "text/plain; charset=utf-8"
    if extension == ".csv":
        output = io.StringIO(newline="")
        writer = csv.writer(output)
        writer.writerows(line.split("\t") for line in text.splitlines())
        return output.getvalue().encode("utf-8-sig"), extension, "text/csv"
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
    filename, extension, text = await _read_upload(file)
    edited = await generate_document_text(instruction, text, editing=True)
    data, output_extension, media_type = _build_edited_file(edited, extension)
    safe_stem = re.sub(r"[^A-Za-z0-9._-]+", "_", PurePath(filename).stem)[:80] or "document"
    output_name = f"{safe_stem}_edited{output_extension}"
    return Response(
        data,
        media_type=media_type,
        headers={"Content-Disposition": f'attachment; filename="{output_name}"'},
    )
