from __future__ import annotations

import asyncio
import base64
import html
import logging
import smtplib
import ssl
from email.message import EmailMessage
from typing import Any
from urllib.parse import quote

import httpx

from .config import Settings
from .feedback_card import (
    load_brand_logo_bytes,
    render_official_feedback_card_png,
    save_feedback_card_png,
    sign_card_token,
)

logger = logging.getLogger("tobi.feedback")

_COMPLAINT_KEYWORDS = (
    "مشكلة",
    "شكوى",
    "عطل",
    "خطأ",
    "فشل",
    "لا يعمل",
    "ما شغال",
    "توقف",
    "بطيء",
    "سيئ",
    "رديء",
    "خراب",
    "تأخير",
    "انقطاع",
)

_RATING_LABELS = {
    5: "ممتاز واستثنائي",
    4: "رائع وجيد جداً",
    3: "جيد ومقبول",
    2: "يحتاج إلى تحسين",
    1: "ضعيف ويتطلب متابعة",
}


def has_whatsapp_auto_configured(config: Settings) -> bool:
    """Returns True when any automated WhatsApp delivery gateway is configured."""
    wa_digits = normalize_whatsapp_digits(config.feedback_whatsapp_number)
    if (config.feedback_whatsapp_webhook_url or "").strip():
        return True
    if not wa_digits:
        return False
    return bool(
        (config.whatsapp_cloud_token and config.whatsapp_phone_number_id)
        or (config.ultramsg_instance_id and config.ultramsg_token)
        or (config.green_api_id and config.green_api_token)
        or config.callmebot_whatsapp_apikey
    )


def normalize_whatsapp_digits(raw: str) -> str:
    return "".join(ch for ch in raw if ch.isdigit())


def resolve_feedback_kind(
    *,
    comment: str,
    rating: int | None = None,
    category: str | None = None,
) -> str:
    if category in {"rating", "complaint", "feedback"}:
        return category
    lowered = comment.lower()
    if any(word in lowered for word in _COMPLAINT_KEYWORDS):
        return "complaint"
    if rating is not None:
        if rating <= 2:
            return "complaint"
        return "rating"
    return "feedback"


def format_star_summary(rating: int | None) -> str:
    if rating is None:
        return ""
    clamped = max(1, min(5, int(rating)))
    stars = ("★" * clamped) + ("☆" * (5 - clamped))
    label = _RATING_LABELS.get(clamped, "")
    return f"{stars} ({clamped} من 5 نجمات — {label})"


def format_feedback_subject(
    *,
    kind: str,
    rating: int | None,
    sender_short: str,
) -> str:
    if kind == "complaint":
        return f"تطبيق توبي الرسمي | شكوى وملاحظة رسمية من {sender_short}"
    if kind == "rating" and rating is not None:
        stars = "★" * max(1, min(5, int(rating)))
        return f"تطبيق توبي الرسمي | تقييم رسمي ({stars}) من {sender_short}"
    return f"تطبيق توبي الرسمي | رسالة وملاحظة من {sender_short}"


def format_feedback_message(
    *,
    comment: str,
    sender_label: str,
    created_at: str,
    feedback_id: str,
    rating: int | None = None,
    kind: str = "feedback",
    public_logo_url: str | None = None,
    share_url: str | None = None,
) -> str:
    clean_comment = comment.strip()
    star_summary = format_star_summary(rating)
    if kind == "complaint":
        opening = (
            "السلام عليكم ورحمة الله وبركاته،،\n"
            "تحية احترام وتقدير من أسرة *تطبيق توبي الرسمي*.\n\n"
            "نرفع إلى عنايتكم *بلاغاً / شكوى رسمية* وردت من أحد مستخدمي التطبيق للمراجعة والمعالجة الفورية:"
        )
        type_title = "شكوى رسمية / طلب متابعة"
        closing = (
            "نرجو التكرم بمراجعتها ومعالجتها خدمةً لمستخدمي توبي الكرام،،\n"
            "*مع خالص الاحترام، إدارة تطبيق توبي الرسمي — Tobi AI*"
        )
    elif kind == "rating":
        opening = (
            "السلام عليكم ورحمة الله وبركاته،،\n"
            "تحية طيبة مفعمة بالتقدير من أسرة *تطبيق توبي الرسمي*.\n\n"
            "يسعدنا إحاطتكم بورود *تقييم رسمي جديد* من أحد مستخدمي التطبيق عبر واجهة التقييم والملاحظات:"
        )
        type_title = "تقييم مستخدم رسمي"
        closing = (
            "شاكرين لكم متابعتكم المستمرة وحرصكم على الارتقاء بتجربة المستخدمين،،\n"
            "*مع خالص التقدير والاحترام، إدارة تطبيق توبي الرسمي — Tobi AI*"
        )
    else:
        opening = (
            "السلام عليكم ورحمة الله وبركاته،،\n"
            "تحية ودٍّ وتقدير من أسرة *تطبيق توبي الرسمي*.\n\n"
            "تفضّل أحد مستخدمي التطبيق بمشاركة هذه *الملاحظة الرسمية* دعماً لتطوير جودة الخدمة:"
        )
        type_title = "ملاحظة / اقتراح رسمي"
        closing = (
            "نسعد دوماً بتواصلكم واهتمامكم الدائم بمستقبل تطبيق توبي،،\n"
            "*مع خالص التقدير، إدارة تطبيق توبي الرسمي — Tobi AI*"
        )

    lines = [
        "╔══════════════════════════════╗",
        "   ✦ تطبيق توبي الرسمي • TOBI AI ✦",
        "╚══════════════════════════════╝",
    ]
    if share_url:
        lines.append(f"🖼️ *بطاقة الخطاب والشعار:* {share_url}")
    elif public_logo_url:
        lines.append(f"🖼️ *شعار التطبيق:* {public_logo_url}")
    else:
        lines.append("🖼️ *الشعار:* توبي الرسمي (TOBI AI)")
    lines.extend(
        [
            "",
            opening,
            "",
            f"📌 *التصنيف:* {type_title}",
        ]
    )
    if star_summary:
        lines.append(f"⭐ *التقييم الممنوح:* {star_summary}")
    lines.extend(
        [
            "📝 *نص الرسالة والملاحظة:*",
            f"«{clean_comment}»",
            "",
            "──────────────────────────",
            f"👤 *المُرسِل:* {sender_label}",
            f"🕒 *التاريخ والوقت:* {created_at}",
            f"🔖 *رقم المرجع:* {feedback_id}",
            "──────────────────────────",
            "",
            closing,
        ]
    )
    return "\n".join(lines)


def _decode_card_image(raw: str | None) -> bytes | None:
    if not raw:
        return None
    cleaned = raw.strip()
    if "," in cleaned and cleaned.lower().startswith("data:"):
        cleaned = cleaned.split(",", 1)[1]
    try:
        data = base64.b64decode(cleaned, validate=True)
    except Exception:
        return None
    if len(data) < 8 or len(data) > 2_500_000:
        return None
    return data


def build_official_email_html(
    *,
    comment: str,
    sender_label: str,
    created_at: str,
    feedback_id: str,
    rating: int | None,
    kind: str,
    logo_src: str | None,
    card_src: str | None = None,
) -> str:
    safe_comment = html.escape(comment.strip()).replace("\n", "<br>")
    safe_sender = html.escape(sender_label)
    safe_time = html.escape(created_at)
    safe_id = html.escape(feedback_id)
    star_summary = format_star_summary(rating)

    if kind == "complaint":
        badge_bg = "#FEE2E2"
        badge_fg = "#991B1B"
        badge_text = "شكوى رسمية / طلب متابعة"
        intro = "نرفع إلى عنايتكم هذه الشكوى الرسمية الواردة من أحد مستخدمي تطبيق توبي للتكرم بمراجعتها ومعالجتها:"
        closing = "مع خالص الاحترام، إدارة تطبيق توبي الرسمي — Tobi AI"
    elif kind == "rating":
        badge_bg = "#FEF3C7"
        badge_fg = "#92400E"
        badge_text = "تقييم مستخدم رسمي"
        intro = "يسعدنا إحاطتكم بورود تقييم جديد وملاحظات كريمة من أحد مستخدمي تطبيق توبي:"
        closing = "مع خالص التقدير والامتنان، إدارة تطبيق توبي الرسمي — Tobi AI"
    else:
        badge_bg = "#E0F2FE"
        badge_fg = "#075985"
        badge_text = "ملاحظة رسمية واقتراح"
        intro = "تفضّل أحد مستخدمي تطبيق توبي بإرسال هذه الملاحظة الرسمية للمراجعة:"
        closing = "مع أطيب التحيات، إدارة تطبيق توبي الرسمي — Tobi AI"

    logo_block = (
        f'<img src="{html.escape(logo_src)}" alt="شعار توبي" '
        'width="60" height="60" '
        'style="border-radius:14px;border:2px solid rgba(255,255,255,0.35);background:#fff;display:block;object-fit:cover;" />'
        if logo_src
        else '<div style="width:60px;height:60px;border-radius:14px;background:#00B4EE;color:#fff;font-weight:800;font-size:20px;line-height:60px;text-align:center;">TOBI</div>'
    )

    star_block = (
        f'<div style="margin:14px 0;padding:12px 16px;background:#FFFBEB;border:1px solid #FDE68A;border-radius:12px;color:#92400E;font-size:15px;font-weight:700;">'
        f'⭐ التقييم: {html.escape(star_summary)}'
        "</div>"
        if star_summary
        else ""
    )

    card_block = (
        f'<div style="margin:20px 0 8px 0;text-align:center;">'
        f'<div style="font-size:12.5px;font-weight:700;color:#475569;margin-bottom:8px;">بطاقة الخطاب الرسمي المدمجة مع شعار توبي:</div>'
        f'<img src="{html.escape(card_src)}" alt="بطاقة الخطاب الرسمي وشعار توبي" '
        f'style="max-width:100%;border-radius:16px;border:1px solid #CBD5E1;box-shadow:0 8px 20px rgba(4,43,62,0.12);" />'
        "</div>"
        if card_src
        else ""
    )

    return f"""<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head><meta charset="utf-8"></head>
<body style="margin:0;padding:24px;background:#F1F5F9;font-family:'Segoe UI',Tahoma,Arial,sans-serif;direction:rtl;text-align:right;color:#0F172A;">
  <div style="max-width:640px;margin:0 auto;background:#FFFFFF;border-radius:20px;overflow:hidden;border:1px solid #CBD5E1;box-shadow:0 12px 30px rgba(4,43,62,0.10);">
    <div style="background:linear-gradient(135deg,#042B3E 0%,#08698F 55%,#00B4EE 100%);padding:22px 24px;color:#FFFFFF;">
      <table width="100%" cellpadding="0" cellspacing="0" border="0" style="direction:rtl;">
        <tr>
          <td width="72" valign="middle">{logo_block}</td>
          <td valign="middle" style="padding-right:12px;">
            <div style="font-size:20px;font-weight:800;letter-spacing:0.2px;">تطبيق توبي الرسمي • TOBI AI</div>
            <div style="font-size:13px;color:#E0F2FE;margin-top:4px;">خطاب رسمي للملاحظات وتقييمات المستخدمين</div>
          </td>
        </tr>
      </table>
    </div>
    <div style="padding:24px;">
      <div style="display:inline-block;padding:6px 14px;border-radius:999px;background:{badge_bg};color:{badge_fg};font-size:13px;font-weight:700;margin-bottom:14px;">
        {html.escape(badge_text)}
      </div>
      <p style="margin:0 0 8px 0;font-size:15px;font-weight:700;color:#0F172A;">السلام عليكم ورحمة الله وبركاته،،</p>
      <p style="margin:0 0 14px 0;font-size:14.5px;line-height:1.75;color:#334155;">{html.escape(intro)}</p>
      {star_block}
      <div style="margin:14px 0 18px 0;padding:16px 18px;background:#F8FAFC;border-right:4px solid #08698F;border-radius:12px;font-size:15px;line-height:1.8;color:#0F172A;">
        {safe_comment}
      </div>
      <table width="100%" cellpadding="8" cellspacing="0" border="0" style="background:#F8FAFC;border-radius:12px;border:1px solid #E2E8F0;font-size:13px;color:#334155;">
        <tr><td style="font-weight:700;width:130px;color:#0F172A;">المُرسِل:</td><td>{safe_sender}</td></tr>
        <tr><td style="font-weight:700;color:#0F172A;">الوقت والتاريخ:</td><td dir="ltr" style="text-align:right;">{safe_time}</td></tr>
        <tr><td style="font-weight:700;color:#0F172A;">رقم المرجع:</td><td dir="ltr" style="text-align:right;">{safe_id}</td></tr>
      </table>
      {card_block}
      <p style="margin:20px 0 0 0;font-size:13.5px;font-weight:700;color:#08698F;">{html.escape(closing)}</p>
    </div>
  </div>
</body>
</html>"""


def build_feedback_links(
    *,
    comment: str,
    sender_label: str,
    created_at: str,
    feedback_id: str,
    email_recipient: str,
    whatsapp_number: str,
    rating: int | None = None,
    kind: str = "feedback",
    public_logo_url: str | None = None,
    share_url: str | None = None,
) -> dict[str, str]:
    body = format_feedback_message(
        comment=comment,
        sender_label=sender_label,
        created_at=created_at,
        feedback_id=feedback_id,
        rating=rating,
        kind=kind,
        public_logo_url=public_logo_url,
        share_url=share_url,
    )
    sender_short = sender_label.split(" (", 1)[0].strip() or "مستخدم توبي"
    subject = format_feedback_subject(
        kind=kind, rating=rating, sender_short=sender_short
    )
    wa_digits = normalize_whatsapp_digits(whatsapp_number)
    whatsapp_url = (
        f"https://wa.me/{wa_digits}?text={quote(body, safe='')}"
        if wa_digits
        else ""
    )
    clean_email = email_recipient.strip()
    mailto_url = (
        f"mailto:{clean_email}"
        f"?subject={quote(subject, safe='')}"
        f"&body={quote(body, safe='')}"
        if clean_email
        else ""
    )
    return {
        "subject": subject,
        "message_text": body,
        "whatsapp_url": whatsapp_url,
        "mailto_url": mailto_url,
    }


def _send_smtp_email_sync(
    *,
    smtp_host: str,
    smtp_port: int,
    smtp_username: str,
    smtp_password: str,
    from_email: str,
    recipient_email: str,
    subject: str,
    body_text: str,
    use_tls: bool,
    html_body: str | None = None,
    logo_bytes: bytes | None = None,
    card_bytes: bytes | None = None,
) -> None:
    msg = EmailMessage()
    msg["From"] = from_email or smtp_username
    msg["To"] = recipient_email
    msg["Subject"] = subject
    msg.set_content(body_text, charset="utf-8")

    if html_body:
        msg.add_alternative(html_body, subtype="html", charset="utf-8")
        html_part = msg.get_payload()[1]
        if logo_bytes:
            html_part.add_related(
                logo_bytes,
                maintype="image",
                subtype="png",
                cid="<tobi-logo>",
                filename="tobi_logo.png",
            )
        if card_bytes:
            html_part.add_related(
                card_bytes,
                maintype="image",
                subtype="png",
                cid="<tobi-card>",
                filename="tobi_official_letter.png",
            )

    if card_bytes:
        msg.add_attachment(
            card_bytes,
            maintype="image",
            subtype="png",
            filename="tobi_official_letter.png",
        )
    elif logo_bytes:
        msg.add_attachment(
            logo_bytes,
            maintype="image",
            subtype="png",
            filename="tobi_logo.png",
        )

    context = ssl.create_default_context()
    if smtp_port == 465:
        with smtplib.SMTP_SSL(
            smtp_host, smtp_port, timeout=15, context=context
        ) as server:
            server.login(smtp_username, smtp_password)
            server.send_message(msg)
        return

    with smtplib.SMTP(smtp_host, smtp_port, timeout=15) as server:
        if use_tls:
            server.starttls(context=context)
        server.login(smtp_username, smtp_password)
        server.send_message(msg)


async def _send_whatsapp_image_cloud(
    *,
    token: str,
    phone_number_id: str,
    recipient_digits: str,
    caption: str,
    card_bytes: bytes,
) -> bool:
    headers = {"Authorization": f"Bearer {token}"}
    async with httpx.AsyncClient(timeout=20.0) as client:
        upload = await client.post(
            f"https://graph.facebook.com/v20.0/{phone_number_id}/media",
            headers=headers,
            data={"messaging_product": "whatsapp"},
            files={
                "file": ("tobi_official_letter.png", card_bytes, "image/png"),
            },
        )
        if not (200 <= upload.status_code < 300):
            logger.warning("WhatsApp Cloud media upload failed (%s)", upload.status_code)
            return False
        media_id = (upload.json() or {}).get("id")
        if not media_id:
            return False
        send_res = await client.post(
            f"https://graph.facebook.com/v20.0/{phone_number_id}/messages",
            headers={**headers, "Content-Type": "application/json"},
            json={
                "messaging_product": "whatsapp",
                "to": recipient_digits,
                "type": "image",
                "image": {
                    "id": media_id,
                    "caption": caption[:1024],
                },
            },
        )
        if 200 <= send_res.status_code < 300:
            return True
        logger.warning("WhatsApp Cloud message send failed (%s)", send_res.status_code)
        return False


async def deliver_feedback_notifications(
    *,
    config: Settings,
    comment: str,
    user: dict[str, Any],
    created_at: str,
    feedback_id: str,
    rating: int | None = None,
    category: str | None = None,
    card_image_b64: str | None = None,
    public_base_url: str | None = None,
    public_logo_url: str | None = None,
) -> dict[str, Any]:
    """Generates merged Logo+Letter PNG card and dispatches Email/WhatsApp notifications when configured."""
    email_recipient = config.feedback_notify_email.strip()
    wa_digits = normalize_whatsapp_digits(config.feedback_whatsapp_number)
    sender_email = str(user.get("email") or "").strip()
    sender_name = str(user.get("display_name") or "").strip()
    if sender_email:
        sender_label = (
            f"{sender_name} ({sender_email})"
            if sender_name and sender_name != sender_email
            else sender_email
        )
    else:
        sender_label = sender_name or f"حساب ضيف ({user.get('id', 'guest')})"

    kind = resolve_feedback_kind(
        comment=comment, rating=rating, category=category
    )
    logo_bytes = load_brand_logo_bytes()
    card_bytes = _decode_card_image(card_image_b64)
    if card_bytes is None:
        card_bytes = await asyncio.to_thread(
            render_official_feedback_card_png,
            comment=comment,
            sender_label=sender_label,
            created_at=created_at,
            feedback_id=feedback_id,
            rating=rating,
            kind=kind,
            logo_bytes=logo_bytes,
        )

    await asyncio.to_thread(
        save_feedback_card_png, config.data_dir, feedback_id, card_bytes
    )

    effective_base_url = (public_base_url or config.public_base_url or "").strip().rstrip("/")
    card_url: str | None = None
    share_url: str | None = None
    if effective_base_url:
        sig = sign_card_token(config.data_dir, feedback_id)
        card_url = f"{effective_base_url}/feedback/card/{feedback_id}.png?sig={sig}"
        share_url = f"{effective_base_url}/feedback/share/{feedback_id}?sig={sig}"

    effective_logo_url = (
        public_logo_url
        or config.public_logo_url
        or (f"{effective_base_url}/brand/logo" if effective_base_url else None)
    )
    logo_src = "cid:tobi-logo" if logo_bytes else effective_logo_url
    card_src = "cid:tobi-card" if card_bytes else card_url

    links = build_feedback_links(
        comment=comment,
        sender_label=sender_label,
        created_at=created_at,
        feedback_id=feedback_id,
        email_recipient=email_recipient,
        whatsapp_number=wa_digits,
        rating=rating,
        kind=kind,
        public_logo_url=effective_logo_url,
        share_url=share_url,
    )
    subject = links["subject"]
    body_text = links["message_text"]
    html_body = build_official_email_html(
        comment=comment,
        sender_label=sender_label,
        created_at=created_at,
        feedback_id=feedback_id,
        rating=rating,
        kind=kind,
        logo_src=logo_src,
        card_src=card_src,
    )

    card_b64_out = base64.b64encode(card_bytes).decode("ascii")
    email_sent = False
    whatsapp_sent = False
    channels_sent: list[str] = []

    if email_recipient and config.resend_api_key:
        try:
            attachments: list[dict[str, str]] = [
                {
                    "filename": "tobi_official_letter.png",
                    "content": card_b64_out,
                    "content_id": "tobi-card",
                }
            ]
            if logo_bytes:
                attachments.append(
                    {
                        "filename": "tobi_logo.png",
                        "content": base64.b64encode(logo_bytes).decode("ascii"),
                        "content_id": "tobi-logo",
                    }
                )
            async with httpx.AsyncClient(timeout=20.0) as client:
                res = await client.post(
                    "https://api.resend.com/emails",
                    headers={
                        "Authorization": f"Bearer {config.resend_api_key}",
                        "Content-Type": "application/json",
                    },
                    json={
                        "from": config.resend_from_email
                        or "Tobi Official <onboarding@resend.dev>",
                        "to": [email_recipient],
                        "subject": subject,
                        "text": body_text,
                        "html": html_body,
                        "attachments": attachments,
                    },
                )
            if 200 <= res.status_code < 300:
                email_sent = True
                channels_sent.append("email")
            else:
                logger.warning("Resend email delivery failed (%s)", res.status_code)
        except Exception as exc:
            logger.warning("Resend email delivery error: %s", exc)

    if (
        not email_sent
        and email_recipient
        and config.smtp_password
        and config.smtp_username
    ):
        try:
            await asyncio.to_thread(
                _send_smtp_email_sync,
                smtp_host=config.smtp_host,
                smtp_port=config.smtp_port,
                smtp_username=config.smtp_username,
                smtp_password=config.smtp_password,
                from_email=config.smtp_from_email,
                recipient_email=email_recipient,
                subject=subject,
                body_text=body_text,
                use_tls=config.smtp_use_tls,
                html_body=html_body,
                logo_bytes=logo_bytes,
                card_bytes=card_bytes,
            )
            email_sent = True
            channels_sent.append("email")
        except Exception as exc:
            logger.warning("SMTP email delivery error: %s", exc)

    if config.feedback_whatsapp_webhook_url:
        try:
            async with httpx.AsyncClient(timeout=20.0) as client:
                res = await client.post(
                    config.feedback_whatsapp_webhook_url,
                    json={
                        "number": wa_digits,
                        "phone": wa_digits,
                        "message": body_text,
                        "comment": comment,
                        "rating": rating,
                        "category": kind,
                        "sender": sender_label,
                        "feedback_id": feedback_id,
                        "created_at": created_at,
                        "logo_url": effective_logo_url,
                        "card_url": card_url,
                        "card_image_b64": card_b64_out,
                    },
                )
            if 200 <= res.status_code < 300:
                whatsapp_sent = True
                channels_sent.append("whatsapp")
            else:
                logger.warning(
                    "WhatsApp webhook delivery failed (%s)", res.status_code
                )
        except Exception as exc:
            logger.warning("WhatsApp webhook delivery error: %s", exc)
    elif config.whatsapp_cloud_token and config.whatsapp_phone_number_id and wa_digits:
        try:
            ok = await _send_whatsapp_image_cloud(
                token=config.whatsapp_cloud_token,
                phone_number_id=config.whatsapp_phone_number_id,
                recipient_digits=wa_digits,
                caption=body_text,
                card_bytes=card_bytes,
            )
            if ok:
                whatsapp_sent = True
                channels_sent.append("whatsapp")
        except Exception as exc:
            logger.warning("WhatsApp Cloud delivery error: %s", exc)
    elif config.ultramsg_instance_id and config.ultramsg_token and wa_digits:
        try:
            async with httpx.AsyncClient(timeout=20.0) as client:
                res = await client.post(
                    f"https://api.ultramsg.com/{config.ultramsg_instance_id}/messages/image",
                    data={
                        "token": config.ultramsg_token,
                        "to": wa_digits,
                        "image": card_b64_out,
                        "caption": body_text[:1024],
                    },
                )
            if 200 <= res.status_code < 300:
                whatsapp_sent = True
                channels_sent.append("whatsapp")
            else:
                logger.warning("UltraMsg delivery failed (%s)", res.status_code)
        except Exception as exc:
            logger.warning("UltraMsg delivery error: %s", exc)
    elif config.green_api_id and config.green_api_token and wa_digits:
        try:
            async with httpx.AsyncClient(timeout=20.0) as client:
                res = await client.post(
                    f"https://api.green-api.com/waInstance{config.green_api_id}/sendFileByUpload/{config.green_api_token}",
                    data={
                        "chatId": f"{wa_digits}@c.us",
                        "caption": body_text[:1024],
                    },
                    files={
                        "file": ("tobi_official_letter.png", card_bytes, "image/png"),
                    },
                )
            if 200 <= res.status_code < 300:
                whatsapp_sent = True
                channels_sent.append("whatsapp")
            else:
                logger.warning("Green-API delivery failed (%s)", res.status_code)
        except Exception as exc:
            logger.warning("Green-API delivery error: %s", exc)
    elif config.callmebot_whatsapp_apikey and wa_digits:
        try:
            async with httpx.AsyncClient(timeout=15.0) as client:
                res = await client.get(
                    "https://api.callmebot.com/whatsapp.php",
                    params={
                        "phone": wa_digits,
                        "text": body_text,
                        "apikey": config.callmebot_whatsapp_apikey,
                    },
                )
            if 200 <= res.status_code < 300:
                whatsapp_sent = True
                channels_sent.append("whatsapp")
            else:
                logger.warning(
                    "CallMeBot WhatsApp delivery failed (%s)", res.status_code
                )
        except Exception as exc:
            logger.warning("CallMeBot WhatsApp delivery error: %s", exc)

    return {
        "saved": True,
        "category": kind,
        "rating": rating,
        "logo_attached": logo_bytes is not None,
        "card_attached": True,
        "card_image_b64": card_b64_out,
        "card_url": card_url,
        "share_url": share_url,
        "email_recipient": email_recipient,
        "email_subject": subject,
        "whatsapp_number": wa_digits,
        "email_sent": email_sent,
        "whatsapp_sent": whatsapp_sent,
        "whatsapp_url": links["whatsapp_url"],
        "mailto_url": links["mailto_url"],
        "letter_text": body_text,
        "channels_sent": channels_sent,
    }
