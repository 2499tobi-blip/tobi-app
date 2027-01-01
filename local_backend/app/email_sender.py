from __future__ import annotations

import asyncio
import html
import logging
import smtplib
from email.message import EmailMessage

import httpx

from .config import Settings

logger = logging.getLogger(__name__)


def has_email_delivery_configured(config: Settings) -> bool:
    """Returns True when either Resend API or SMTP credentials are configured."""
    if (config.resend_api_key or "").strip():
        return True
    return bool(
        (config.smtp_username or "").strip() and (config.smtp_password or "").strip()
    )


def _send_smtp_plain_email_sync(
    *,
    smtp_host: str,
    smtp_port: int,
    smtp_username: str,
    smtp_password: str,
    from_email: str,
    recipient_email: str,
    subject: str,
    body_text: str,
    html_body: str,
    use_tls: bool,
) -> None:
    msg = EmailMessage()
    msg["From"] = f"Tobi AI <{from_email}>" if "<" not in from_email else from_email
    msg["To"] = recipient_email
    msg["Subject"] = subject
    msg.set_content(body_text, subtype="plain", charset="utf-8")
    msg.add_alternative(html_body, subtype="html", charset="utf-8")

    if smtp_port == 465:
        with smtplib.SMTP_SSL(smtp_host, smtp_port, timeout=20) as server:
            server.ehlo()
            server.login(smtp_username, smtp_password)
            server.send_message(msg)
        return

    with smtplib.SMTP(smtp_host, smtp_port, timeout=20) as server:
        server.ehlo()
        if use_tls:
            server.starttls()
            server.ehlo()
        server.login(smtp_username, smtp_password)
        server.send_message(msg)


async def send_transactional_email(
    config: Settings,
    *,
    recipient: str,
    subject: str,
    text_body: str,
    html_body: str,
) -> tuple[bool, str | None]:
    """Delivers an email via Resend or SMTP. Returns (sent, channel)."""
    clean_recipient = recipient.strip()
    if not clean_recipient:
        return False, None

    resend_key = (config.resend_api_key or "").strip()
    if resend_key:
        try:
            async with httpx.AsyncClient(timeout=20.0) as client:
                res = await client.post(
                    "https://api.resend.com/emails",
                    headers={
                        "Authorization": f"Bearer {resend_key}",
                        "Content-Type": "application/json",
                    },
                    json={
                        "from": config.resend_from_email
                        or "Tobi AI <onboarding@resend.dev>",
                        "to": [clean_recipient],
                        "subject": subject,
                        "text": text_body,
                        "html": html_body,
                    },
                )
            if 200 <= res.status_code < 300:
                return True, "resend"
            logger.warning("Resend transactional email failed (%s)", res.status_code)
        except Exception as exc:
            logger.warning("Resend transactional email error: %s", exc)

    smtp_pw = (config.smtp_password or "").strip()
    smtp_user = (config.smtp_username or "").strip()
    if smtp_pw and smtp_user:
        try:
            await asyncio.to_thread(
                _send_smtp_plain_email_sync,
                smtp_host=config.smtp_host,
                smtp_port=config.smtp_port,
                smtp_username=smtp_user,
                smtp_password=smtp_pw,
                from_email=config.smtp_from_email or smtp_user,
                recipient_email=clean_recipient,
                subject=subject,
                body_text=text_body,
                html_body=html_body,
                use_tls=config.smtp_use_tls,
            )
            return True, "smtp"
        except Exception as exc:
            logger.warning("SMTP transactional email error: %s", exc)

    return False, None


def build_otp_email_content(
    *, email: str, code: str, purpose: str, ttl_minutes: int = 10
) -> tuple[str, str, str]:
    """Builds subject, plain-text, and branded RTL Arabic HTML for an OTP email."""
    safe_email = html.escape(email)
    safe_code = html.escape(code)
    if purpose == "reset":
        subject = "تطبيق توبي • رمز إعادة تعيين كلمة المرور"
        title = "إعادة تعيين كلمة المرور"
        intro = (
            "تلقّينا طلباً لإعادة تعيين كلمة المرور الخاصة بحسابك في تطبيق توبي. "
            "أدخل رمز التحقق التالي لإتمام التعيين:"
        )
    else:
        subject = "تطبيق توبي • رمز تأكيد البريد الإلكتروني"
        title = "تأكيد البريد الإلكتروني لإنشاء الحساب"
        intro = (
            "أهلاً بك في تطبيق توبي (TOBI AI)! لإكمال إنشاء حسابك وتأكيد بريدك الإلكتروني، "
            "أدخل رمز التحقق المكوّن من 6 أرقام التالي:"
        )

    text_body = (
        f"تطبيق توبي الرسمي • TOBI AI\n"
        f"{title}\n\n"
        f"{intro}\n\n"
        f"رمز التحقق: {code}\n"
        f"صلاحية الرمز: {ttl_minutes} دقائق\n\n"
        f"البريد: {email}\n"
        f"إذا لم تطلب هذا الإجراء، يمكنك تجاهل هذه الرسالة بأمان."
    )

    html_body = f"""<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head><meta charset="utf-8"></head>
<body style="margin:0;padding:24px;background:#F1F5F9;font-family:'Segoe UI',Tahoma,Arial,sans-serif;color:#0F172A;">
  <div style="max-width:560px;margin:0 auto;background:#FFFFFF;border-radius:18px;overflow:hidden;border:1px solid #CBD5E1;">
    <div style="background:linear-gradient(135deg,#042B3E 0%,#08698F 65%,#00B4EE 100%);padding:22px 24px;color:#FFFFFF;">
      <div style="font-size:20px;font-weight:800;">تطبيق توبي الرسمي • TOBI AI</div>
      <div style="font-size:13px;opacity:0.9;margin-top:4px;">{html.escape(title)}</div>
    </div>
    <div style="padding:24px;">
      <p style="margin:0 0 16px 0;font-size:15px;line-height:1.75;color:#1E293B;">{html.escape(intro)}</p>
      <div style="margin:18px 0;padding:18px;background:#F0F9FF;border:2px dashed #0284C7;border-radius:14px;text-align:center;">
        <div style="font-size:12px;font-weight:700;color:#0369A1;margin-bottom:6px;">رمز التحقق الخاص بك</div>
        <div dir="ltr" style="font-size:34px;letter-spacing:8px;font-weight:800;color:#042B3E;">{safe_code}</div>
        <div style="font-size:12px;color:#64748B;margin-top:8px;">صالح لمدة {ttl_minutes} دقائق</div>
      </div>
      <p style="margin:12px 0 0 0;font-size:13px;color:#475569;">البريد المسجّل: <span dir="ltr">{safe_email}</span></p>
      <p style="margin:10px 0 0 0;font-size:12px;color:#64748B;">إذا لم تطلب هذا الرمز، تجاهل هذه الرسالة ولا تشارك الرمز مع أي شخص.</p>
    </div>
  </div>
</body>
</html>"""
    return subject, text_body, html_body
