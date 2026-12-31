from __future__ import annotations

import html
import json
from typing import Any


def render_shared_room_html(
    *,
    token: str,
    title: str,
    owner_name: str,
    allow_continue: bool,
    messages: list[dict[str, Any]],
    participants: list[str],
    updated_at: str,
    base_url: str,
    app_web_url: str = "https://2499tobi-blip.github.io/tobi-app/",
) -> str:
    safe_title = html.escape(title or "محادثة توبي المشتركة")
    safe_owner = html.escape(owner_name or "صاحب المحادثة")
    safe_base = base_url.rstrip("/")
    logo_url = html.escape(f"{safe_base}/brand/logo", quote=True)
    qr_svg_url = html.escape(f"{safe_base}/s/{token}/qr.svg", quote=True)
    share_url = html.escape(f"{safe_base}/s/{token}", quote=True)
    app_join_url = html.escape(
        f"{app_web_url.rstrip('/')}/?room={token}",
        quote=True,
    )

    initial_state = json.dumps(
        {
            "token": token,
            "title": title,
            "owner_name": owner_name,
            "allow_continue": allow_continue,
            "messages": messages,
            "participants": participants,
            "updated_at": updated_at,
            "base_url": safe_base,
            "share_url": f"{safe_base}/s/{token}",
            "qr_svg_url": f"{safe_base}/s/{token}/qr.svg",
            "app_join_url": f"{app_web_url.rstrip('/')}/?room={token}",
        },
        ensure_ascii=False,
    ).replace("</", "<\\/")

    return f"""<!DOCTYPE html>
<html lang="ar" dir="rtl" data-theme="dark">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,viewport-fit=cover" />
  <meta name="theme-color" content="#131314" />
  <title>{safe_title} • Tobi AI</title>
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=Noto+Sans+Arabic:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  <style>
    :root {{
      --canvas: #131314;
      --surface: #1E1F20;
      --surface-high: #282A2C;
      --surface-hover: #333537;
      --active-pill: #004A77;
      --active-pill-ink: #C2E7FF;
      --accent: #A8C7FA;
      --accent-ink: #062E6F;
      --coral: #F28B82;
      --green: #81C995;
      --hairline: #3C4043;
      --text-primary: #E3E3E3;
      --text-secondary: #C4C7C5;
      --text-muted: #9AA0A6;
      --code-bg: #0D0E10;
      --shadow: 0 10px 30px rgba(0, 0, 0, 0.35);
      --glass: rgba(30, 31, 32, 0.86);
      --title-grad: linear-gradient(120deg, #38BDF8, #A78BFA, #F472B6, #A8C7FA);
    }}
    html[data-theme="light"] {{
      --canvas: #F3F6FB;
      --surface: #FFFFFF;
      --surface-high: #E9EFF8;
      --surface-hover: #DCE5F2;
      --active-pill: rgba(29, 99, 220, 0.14);
      --active-pill-ink: #1D63DC;
      --accent: #1D63DC;
      --accent-ink: #FFFFFF;
      --coral: #DC2626;
      --green: #16A34A;
      --hairline: #D0D9E8;
      --text-primary: #101828;
      --text-secondary: #344054;
      --text-muted: #667085;
      --code-bg: #111827;
      --shadow: 0 8px 24px rgba(15, 23, 42, 0.08);
      --glass: rgba(255, 255, 255, 0.88);
      --title-grad: linear-gradient(120deg, #1D4ED8, #6D28D9, #0E7490);
    }}
    * {{ box-sizing: border-box; }}
    html, body {{
      margin: 0;
      padding: 0;
      height: 100%;
      background: var(--canvas);
      color: var(--text-primary);
      font-family: "Noto Sans Arabic", "Inter", system-ui, -apple-system, "Segoe UI", sans-serif;
      -webkit-font-smoothing: antialiased;
    }}
    .app-shell {{
      display: flex;
      flex-direction: column;
      height: 100dvh;
      max-width: 920px;
      margin: 0 auto;
    }}
    /* Header matching Tobi Gemini AppBar */
    .topbar {{
      position: sticky;
      top: 0;
      z-index: 20;
      background: var(--glass);
      backdrop-filter: blur(18px);
      -webkit-backdrop-filter: blur(18px);
      border-bottom: 1px solid var(--hairline);
      padding: 12px 16px 10px;
    }}
    .topbar-row {{
      display: flex;
      align-items: center;
      gap: 10px;
      justify-content: space-between;
      flex-wrap: wrap;
    }}
    .brand-group {{
      display: flex;
      align-items: center;
      gap: 10px;
      min-width: 0;
      flex: 1 1 220px;
    }}
    .logo-wrap {{
      width: 38px;
      height: 38px;
      border-radius: 11px;
      overflow: hidden;
      flex-shrink: 0;
      background: var(--surface-high);
      border: 1px solid var(--hairline);
      box-shadow: 0 0 18px rgba(66, 133, 244, 0.25);
      display: flex;
      align-items: center;
      justify-content: center;
    }}
    .logo-wrap img {{
      width: 100%;
      height: 100%;
      object-fit: cover;
    }}
    .title-block {{
      min-width: 0;
      flex: 1;
    }}
    .room-title {{
      margin: 0;
      font-size: 15.5px;
      font-weight: 800;
      background: var(--title-grad);
      -webkit-background-clip: text;
      background-clip: text;
      color: transparent;
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
    }}
    .room-sub {{
      display: flex;
      align-items: center;
      gap: 6px;
      font-size: 11.5px;
      color: var(--text-muted);
      margin-top: 2px;
      flex-wrap: wrap;
    }}
    .live-dot {{
      width: 7px;
      height: 7px;
      border-radius: 50%;
      background: var(--green);
      display: inline-block;
      box-shadow: 0 0 0 0 rgba(129, 201, 149, 0.6);
      animation: pulse 2s infinite;
    }}
    .live-dot.locked {{
      background: var(--text-muted);
      animation: none;
    }}
    @keyframes pulse {{
      0% {{ box-shadow: 0 0 0 0 rgba(129, 201, 149, 0.65); }}
      70% {{ box-shadow: 0 0 0 6px rgba(129, 201, 149, 0); }}
      100% {{ box-shadow: 0 0 0 0 rgba(129, 201, 149, 0); }}
    }}
    .top-actions {{
      display: flex;
      align-items: center;
      gap: 6px;
      flex-wrap: wrap;
    }}
    .pill-btn {{
      border: 1px solid var(--hairline);
      background: var(--surface-high);
      color: var(--text-primary);
      border-radius: 999px;
      padding: 6px 11px;
      font-size: 12px;
      font-weight: 600;
      font-family: inherit;
      cursor: pointer;
      display: inline-flex;
      align-items: center;
      gap: 5px;
      text-decoration: none;
      transition: background 0.15s ease, border-color 0.15s ease, transform 0.12s ease;
    }}
    .pill-btn:hover {{
      background: var(--surface-hover);
      border-color: var(--accent);
    }}
    .pill-btn:active {{ transform: scale(0.97); }}
    .pill-btn.primary {{
      background: var(--active-pill);
      color: var(--active-pill-ink);
      border-color: transparent;
    }}
    .participants-strip {{
      display: flex;
      align-items: center;
      gap: 6px;
      margin-top: 8px;
      overflow-x: auto;
      padding-bottom: 2px;
      scrollbar-width: none;
    }}
    .participants-strip::-webkit-scrollbar {{ display: none; }}
    .member-chip {{
      display: inline-flex;
      align-items: center;
      gap: 5px;
      padding: 3px 10px;
      border-radius: 999px;
      background: var(--surface);
      border: 1px solid var(--hairline);
      font-size: 11px;
      font-weight: 600;
      color: var(--text-secondary);
      white-space: nowrap;
      flex-shrink: 0;
    }}
    .member-dot {{
      width: 7px;
      height: 7px;
      border-radius: 50%;
      flex-shrink: 0;
    }}
    /* Messages feed */
    .messages-scroll {{
      flex: 1;
      overflow-y: auto;
      padding: 18px 16px 24px;
      display: flex;
      flex-direction: column;
      gap: 16px;
      scroll-behavior: smooth;
    }}
    .msg-row {{
      display: flex;
      flex-direction: column;
      animation: fadeSlide 0.22s ease-out;
    }}
    @keyframes fadeSlide {{
      from {{ opacity: 0; transform: translateY(8px); }}
      to {{ opacity: 1; transform: translateY(0); }}
    }}
    .msg-row.user {{ align-items: flex-start; }}
    .msg-row.ai {{ align-items: stretch; }}
    .user-bubble {{
      max-width: min(620px, 90%);
      background: var(--surface-high);
      border: 1px solid var(--hairline);
      border-radius: 20px;
      padding: 12px 16px;
      line-height: 1.65;
      font-size: 14.5px;
      color: var(--text-primary);
    }}
    .user-bubble.team-note {{
      border-style: dashed;
      border-color: var(--accent);
      background: color-mix(in srgb, var(--active-pill) 32%, var(--surface-high));
    }}
    .sender-head {{
      display: flex;
      align-items: center;
      gap: 7px;
      margin-bottom: 6px;
      flex-wrap: wrap;
    }}
    .sender-avatar {{
      width: 22px;
      height: 22px;
      border-radius: 50%;
      font-size: 11px;
      font-weight: 800;
      display: inline-flex;
      align-items: center;
      justify-content: center;
      color: #fff;
      flex-shrink: 0;
    }}
    .sender-name {{
      font-size: 12px;
      font-weight: 700;
    }}
    .sender-role-tag {{
      font-size: 10px;
      font-weight: 700;
      padding: 1px 7px;
      border-radius: 999px;
      background: var(--surface);
      border: 1px solid var(--hairline);
      color: var(--text-muted);
    }}
    .msg-time {{
      font-size: 10.5px;
      color: var(--text-muted);
      margin-inline-start: auto;
    }}
    .ai-card {{
      max-width: 760px;
      background: var(--surface);
      border: 1px solid var(--hairline);
      border-radius: 22px;
      padding: 14px 16px;
      box-shadow: var(--shadow);
    }}
    .ai-head {{
      display: flex;
      align-items: center;
      gap: 10px;
      margin-bottom: 8px;
    }}
    .ai-badge {{
      display: inline-flex;
      align-items: center;
      gap: 6px;
      font-size: 12.5px;
      font-weight: 700;
      color: var(--accent);
    }}
    .ai-reply-for {{
      font-size: 11px;
      color: var(--text-muted);
      background: var(--surface-high);
      padding: 2px 8px;
      border-radius: 999px;
      border: 1px solid var(--hairline);
    }}
    .md-body {{
      font-size: 15px;
      line-height: 1.72;
      color: var(--text-primary);
      word-break: break-word;
    }}
    .md-body p {{ margin: 0 0 10px; }}
    .md-body p:last-child {{ margin-bottom: 0; }}
    .md-body h1, .md-body h2, .md-body h3 {{
      margin: 12px 0 6px;
      font-weight: 800;
      line-height: 1.35;
      color: var(--text-primary);
    }}
    .md-body h1 {{ font-size: 18px; }}
    .md-body h2 {{ font-size: 16.5px; }}
    .md-body h3 {{ font-size: 15.2px; color: var(--accent); }}
    .md-body ul, .md-body ol {{
      margin: 6px 0 10px;
      padding-inline-start: 22px;
    }}
    .md-body li {{ margin-bottom: 4px; }}
    .md-body blockquote {{
      margin: 8px 0;
      padding: 8px 12px;
      border-inline-start: 3px solid var(--accent);
      background: var(--surface-high);
      border-radius: 10px;
      color: var(--text-secondary);
    }}
    .md-body code.inline-code {{
      font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
      font-size: 13px;
      padding: 2px 6px;
      border-radius: 6px;
      background: var(--surface-high);
      border: 1px solid var(--hairline);
      direction: ltr;
      unicode-bidi: isolate;
    }}
    .code-wrap {{
      margin: 10px 0;
      border-radius: 14px;
      overflow: hidden;
      border: 1px solid var(--hairline);
      background: var(--code-bg);
      direction: ltr;
      text-align: left;
    }}
    .code-head {{
      display: flex;
      justify-content: space-between;
      align-items: center;
      padding: 6px 12px;
      background: rgba(255, 255, 255, 0.05);
      border-bottom: 1px solid rgba(255, 255, 255, 0.08);
      font-size: 11px;
      color: #94a3b8;
    }}
    .code-copy {{
      border: 1px solid rgba(255, 255, 255, 0.16);
      background: rgba(255, 255, 255, 0.08);
      color: #e2e8f0;
      border-radius: 8px;
      padding: 2px 8px;
      font-size: 11px;
      cursor: pointer;
      font-family: inherit;
    }}
    .code-wrap pre {{
      margin: 0;
      padding: 12px;
      overflow-x: auto;
      font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
      font-size: 13px;
      line-height: 1.55;
      color: #f1f5f9;
    }}
    .ai-actions {{
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      margin-top: 10px;
    }}
    .chip-btn {{
      border: 1px solid var(--hairline);
      background: var(--surface-high);
      color: var(--text-primary);
      border-radius: 999px;
      padding: 5px 11px;
      font-size: 11.5px;
      font-weight: 600;
      font-family: inherit;
      cursor: pointer;
    }}
    .chip-btn:hover {{
      border-color: var(--accent);
      background: var(--surface-hover);
    }}
    .thinking-dots {{
      display: inline-flex;
      gap: 4px;
      align-items: center;
      padding: 4px 0;
    }}
    .thinking-dots span {{
      width: 7px;
      height: 7px;
      border-radius: 50%;
      background: var(--accent);
      animation: bounce 1.1s infinite ease-in-out;
    }}
    .thinking-dots span:nth-child(2) {{ animation-delay: 0.15s; }}
    .thinking-dots span:nth-child(3) {{ animation-delay: 0.3s; }}
    @keyframes bounce {{
      0%, 80%, 100% {{ transform: scale(0.7); opacity: 0.45; }}
      40% {{ transform: scale(1.1); opacity: 1; }}
    }}
    /* Bottom Composer matching Tobi GlassSurface Pill */
    .composer-wrap {{
      padding: 8px 14px calc(12px + env(safe-area-inset-bottom));
      background: linear-gradient(to top, var(--canvas) 75%, transparent);
    }}
    .composer-controls {{
      display: flex;
      align-items: center;
      gap: 6px;
      margin-bottom: 8px;
      flex-wrap: wrap;
    }}
    .mode-chip {{
      border: 1px solid var(--hairline);
      background: var(--surface);
      color: var(--text-secondary);
      border-radius: 999px;
      padding: 5px 11px;
      font-size: 11.5px;
      font-weight: 600;
      font-family: inherit;
      cursor: pointer;
    }}
    .mode-chip.active {{
      background: var(--active-pill);
      color: var(--active-pill-ink);
      border-color: transparent;
    }}
    .composer-pill {{
      display: flex;
      align-items: flex-end;
      gap: 8px;
      background: var(--surface);
      border: 1px solid var(--hairline);
      border-radius: 28px;
      padding: 8px 14px 8px 8px;
      box-shadow: var(--shadow);
      transition: border-color 0.15s ease;
    }}
    .composer-pill:focus-within {{
      border-color: var(--accent);
    }}
    .composer-pill textarea {{
      flex: 1;
      border: none;
      outline: none;
      background: transparent;
      color: var(--text-primary);
      font-family: inherit;
      font-size: 14.5px;
      line-height: 1.55;
      resize: none;
      min-height: 24px;
      max-height: 140px;
      padding: 8px 4px;
    }}
    .composer-pill textarea::placeholder {{
      color: var(--text-muted);
    }}
    .send-btn {{
      width: 40px;
      height: 40px;
      border-radius: 50%;
      border: none;
      background: var(--accent);
      color: var(--accent-ink);
      display: inline-flex;
      align-items: center;
      justify-content: center;
      cursor: pointer;
      flex-shrink: 0;
      font-size: 18px;
      font-weight: 800;
      transition: transform 0.12s ease, opacity 0.15s ease;
    }}
    .send-btn:disabled {{
      opacity: 0.45;
      cursor: not-allowed;
    }}
    .send-btn:not(:disabled):active {{ transform: scale(0.93); }}
    .readonly-banner {{
      text-align: center;
      padding: 12px 16px;
      border-radius: 18px;
      background: var(--surface);
      border: 1px solid var(--hairline);
      color: var(--text-secondary);
      font-size: 13px;
    }}
    .jump-new {{
      position: fixed;
      bottom: 124px;
      left: 50%;
      transform: translateX(-50%);
      z-index: 25;
      background: var(--active-pill);
      color: var(--active-pill-ink);
      border: 1px solid var(--accent);
      border-radius: 999px;
      padding: 6px 14px;
      font-size: 12px;
      font-weight: 700;
      cursor: pointer;
      display: none;
      box-shadow: var(--shadow);
    }}
    .error-banner {{
      display: none;
      margin-bottom: 8px;
      padding: 8px 12px;
      border-radius: 12px;
      background: rgba(242, 139, 130, 0.15);
      border: 1px solid var(--coral);
      color: var(--coral);
      font-size: 12.5px;
      font-weight: 600;
    }}
    /* Modal */
    .modal-backdrop {{
      position: fixed;
      inset: 0;
      background: rgba(0, 0, 0, 0.65);
      backdrop-filter: blur(6px);
      display: none;
      align-items: center;
      justify-content: center;
      padding: 16px;
      z-index: 50;
    }}
    .modal-backdrop.open {{ display: flex; }}
    .modal-card {{
      width: 100%;
      max-width: 380px;
      background: var(--surface);
      border: 1px solid var(--hairline);
      border-radius: 24px;
      padding: 20px;
      box-shadow: var(--shadow);
      text-align: center;
    }}
    .modal-card h3 {{
      margin: 0 0 8px;
      font-size: 16.5px;
      color: var(--text-primary);
    }}
    .modal-card p {{
      margin: 0 0 14px;
      font-size: 13px;
      color: var(--text-secondary);
      line-height: 1.5;
    }}
    .qr-box {{
      display: inline-block;
      padding: 12px;
      background: #ffffff;
      border-radius: 18px;
      margin-bottom: 12px;
    }}
    .qr-box img {{
      width: 196px;
      height: 196px;
      display: block;
    }}
    .modal-input {{
      width: 100%;
      padding: 11px 14px;
      border-radius: 14px;
      border: 1px solid var(--hairline);
      background: var(--surface-high);
      color: var(--text-primary);
      font-family: inherit;
      font-size: 14px;
      margin-bottom: 12px;
      outline: none;
    }}
    .modal-input:focus {{ border-color: var(--accent); }}
    .modal-actions {{
      display: flex;
      gap: 8px;
      justify-content: center;
      flex-wrap: wrap;
    }}
  </style>
</head>
<body>
  <div class="app-shell">
    <header class="topbar">
      <div class="topbar-row">
        <div class="brand-group">
          <div class="logo-wrap">
            <img src="{logo_url}" alt="Tobi AI" onerror="this.style.display='none'" />
          </div>
          <div class="title-block">
            <h1 class="room-title" id="roomTitle">{safe_title}</h1>
            <div class="room-sub">
              <span class="live-dot" id="liveDot"></span>
              <span id="roomStatusText">غرفة مشروع مشتركة • مباشرة</span>
              <span>•</span>
              <span>أنشأها: {safe_owner}</span>
            </div>
          </div>
        </div>
        <div class="top-actions">
          <button type="button" class="pill-btn primary" id="nameBtn" title="تغيير اسمك في الغرفة">
            <span>👤</span><span id="myNameLabel">أنت: زميل</span><span>✎</span>
          </button>
          <button type="button" class="pill-btn" id="qrBtn">📱 QR ودعوة</button>
          <button type="button" class="pill-btn" id="themeBtn" title="تبديل المظهر">🌓</button>
          <a class="pill-btn" id="openAppBtn" href="{app_join_url}" target="_blank" rel="noopener">✨ فتح في التطبيق</a>
        </div>
      </div>
      <div class="participants-strip" id="participantsStrip"></div>
    </header>

    <main class="messages-scroll" id="messagesFeed"></main>

    <button type="button" class="jump-new" id="jumpNewBtn">↓ رسائل جديدة</button>

    <section class="composer-wrap" id="composerWrap">
      <div class="error-banner" id="errorBanner"></div>
      <div class="composer-controls" id="composerControls">
        <button type="button" class="mode-chip active" id="modeFastBtn">⚡ سريع</button>
        <button type="button" class="mode-chip" id="modeDeepBtn">🧠 تفكير عميق</button>
        <button type="button" class="mode-chip active" id="askAiBtn">🤖 اسأل توبي مع الفريق</button>
        <button type="button" class="mode-chip" id="teamNoteBtn">💬 رسالة للفريق فقط</button>
      </div>
      <div class="composer-pill" id="composerPill">
        <textarea id="msgInput" rows="1" placeholder="اكتب سؤالك لتوبي أو أضف فكرة فوق كلام زميلك..."></textarea>
        <button type="button" class="send-btn" id="sendBtn" aria-label="إرسال">↑</button>
      </div>
      <div class="readonly-banner" id="readonlyBanner" style="display:none;">
        هذه المحادثة للعرض فقط حالياً — اطلب من صاحب المحادثة تفعيل «مواصلة المحادثة».
      </div>
    </section>
  </div>

  <!-- Name Modal -->
  <div class="modal-backdrop" id="nameModal">
    <div class="modal-card">
      <h3>اسمك في هذه الجلسة</h3>
      <p>يظهر اسمك أمام رسائلك ليعرف زميلك وتوبي من المتحدث أثناء العمل المشترك.</p>
      <input type="text" class="modal-input" id="nameInput" maxlength="40" placeholder="مثال: أحمد، سارة، د. عمر..." />
      <div class="modal-actions">
        <button type="button" class="pill-btn primary" id="saveNameBtn">حفظ الاسم</button>
        <button type="button" class="pill-btn" id="closeNameBtn">إلغاء</button>
      </div>
    </div>
  </div>

  <!-- QR Invite Modal -->
  <div class="modal-backdrop" id="qrModal">
    <div class="modal-card">
      <h3>دعوة زميل للانضمام للغرفة</h3>
      <p>امسح رمز QR بكاميرا الهاتف أو انسخ الرابط ليشارك معك في نفس المحادثة مع توبي.</p>
      <div class="qr-box">
        <img src="{qr_svg_url}" alt="QR Code" id="qrImg" />
      </div>
      <div style="font-size:11.5px;color:var(--accent);word-break:break-all;margin-bottom:12px;direction:ltr;">{share_url}</div>
      <div class="modal-actions">
        <button type="button" class="pill-btn primary" id="copyShareBtn">📋 نسخ الرابط</button>
        <button type="button" class="pill-btn" id="closeQrBtn">إغلاق</button>
      </div>
    </div>
  </div>

  <script>
    (() => {{
      const INIT = {initial_state};
      const TOKEN = INIT.token;
      const STORAGE_THEME = 'tobi.shared.theme';
      const STORAGE_NAME = 'tobi.shared.name.' + TOKEN;
      const STORAGE_ID = 'tobi.shared.client_id';

      let clientId = localStorage.getItem(STORAGE_ID);
      if (!clientId) {{
        clientId = 'c_' + Math.random().toString(36).slice(2, 10);
        localStorage.setItem(STORAGE_ID, clientId);
      }}

      let myName = (localStorage.getItem(STORAGE_NAME) || '').trim();
      let roomTitle = INIT.title || 'محادثة توبي';
      let ownerName = INIT.owner_name || 'صاحب المحادثة';
      let allowContinue = Boolean(INIT.allow_continue);
      let messages = Array.isArray(INIT.messages) ? INIT.messages : [];
      let participants = Array.isArray(INIT.participants) ? INIT.participants : [];
      let lastUpdated = INIT.updated_at || '';
      let mode = 'fast';
      let askAi = true;
      let isSending = false;
      let streamingNode = null;
      let pendingUserBubble = null;

      const feedEl = document.getElementById('messagesFeed');
      const stripEl = document.getElementById('participantsStrip');
      const titleEl = document.getElementById('roomTitle');
      const liveDotEl = document.getElementById('liveDot');
      const statusTextEl = document.getElementById('roomStatusText');
      const nameLabelEl = document.getElementById('myNameLabel');
      const inputEl = document.getElementById('msgInput');
      const sendBtn = document.getElementById('sendBtn');
      const composerControls = document.getElementById('composerControls');
      const composerPill = document.getElementById('composerPill');
      const readonlyBanner = document.getElementById('readonlyBanner');
      const errorBanner = document.getElementById('errorBanner');
      const jumpNewBtn = document.getElementById('jumpNewBtn');

      function applyTheme(t) {{
        const theme = t === 'light' ? 'light' : 'dark';
        document.documentElement.setAttribute('data-theme', theme);
        localStorage.setItem(STORAGE_THEME, theme);
      }}
      applyTheme(localStorage.getItem(STORAGE_THEME) || 'dark');
      document.getElementById('themeBtn').addEventListener('click', () => {{
        const cur = document.documentElement.getAttribute('data-theme');
        applyTheme(cur === 'light' ? 'dark' : 'light');
      }});

      function updateNameUi() {{
        const display = myName || 'زميل';
        nameLabelEl.textContent = 'أنت: ' + display;
      }}
      updateNameUi();

      function avatarColor(name) {{
        const palette = ['#2563EB', '#059669', '#7C3AED', '#D97706', '#DB2777', '#0891B2'];
        let h = 0;
        const s = String(name || 'T');
        for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0;
        return palette[h % palette.length];
      }}

      function esc(s) {{
        return String(s || '')
          .replace(/&/g, '&amp;')
          .replace(/</g, '&lt;')
          .replace(/>/g, '&gt;')
          .replace(/"/g, '&quot;')
          .replace(/'/g, '&#39;');
      }}

      function formatTime(iso) {{
        if (!iso) return '';
        try {{
          const d = new Date(iso);
          if (Number.isNaN(d.getTime())) return '';
          return d.toLocaleTimeString([], {{ hour: '2-digit', minute: '2-digit' }});
        }} catch (_) {{ return ''; }}
      }}

      function renderInlineMd(raw) {{
        let t = esc(raw);
        t = t.replace(/`([^`]+)`/g, '<code class="inline-code">$1</code>');
        t = t.replace(/\\*\\*([^*]+)\\*\\*/g, '<strong>$1</strong>');
        t = t.replace(/(^|\\s)\\*([^*\\n]+)\\*(?=\\s|$|[.,!؟])/g, '$1<em>$2</em>');
        t = t.replace(/(https?:\\/\\/[^\\s<]+)/g, '<a href="$1" target="_blank" rel="noopener" style="color:var(--accent);">$1</a>');
        return t;
      }}

      function renderMarkdown(rawText) {{
        const src = String(rawText || '').replace(/\\r\\n/g, '\\n');
        const blocks = src.split(/(```[\\s\\S]*?```)/g);
        let htmlOut = '';
        for (const block of blocks) {{
          if (!block) continue;
          if (block.startsWith('```') && block.endsWith('```')) {{
            const inner = block.slice(3, -3);
            const firstNl = inner.indexOf('\\n');
            const lang = firstNl >= 0 ? inner.slice(0, firstNl).trim() : 'code';
            const code = firstNl >= 0 ? inner.slice(firstNl + 1) : inner;
            const codeId = 'code_' + Math.random().toString(36).slice(2, 9);
            htmlOut += `<div class="code-wrap"><div class="code-head"><span>${{esc(lang || 'code')}}</span><button type="button" class="code-copy" data-copy-target="${{codeId}}">نسخ الكود</button></div><pre id="${{codeId}}">${{esc(code)}}</pre></div>`;
            continue;
          }}
          const lines = block.split('\\n');
          let inUl = false;
          let inOl = false;
          const closeLists = () => {{
            if (inUl) {{ htmlOut += '</ul>'; inUl = false; }}
            if (inOl) {{ htmlOut += '</ol>'; inOl = false; }}
          }};
          for (const line of lines) {{
            const trimmed = line.trim();
            if (!trimmed) {{
              closeLists();
              continue;
            }}
            if (trimmed.startsWith('### ')) {{
              closeLists();
              htmlOut += `<h3 dir="auto">${{renderInlineMd(trimmed.slice(4))}}</h3>`;
            }} else if (trimmed.startsWith('## ')) {{
              closeLists();
              htmlOut += `<h2 dir="auto">${{renderInlineMd(trimmed.slice(3))}}</h2>`;
            }} else if (trimmed.startsWith('# ')) {{
              closeLists();
              htmlOut += `<h1 dir="auto">${{renderInlineMd(trimmed.slice(2))}}</h1>`;
            }} else if (trimmed.startsWith('> ')) {{
              closeLists();
              htmlOut += `<blockquote dir="auto">${{renderInlineMd(trimmed.slice(2))}}</blockquote>`;
            }} else if (/^[-*•]\\s+/.test(trimmed)) {{
              if (inOl) {{ htmlOut += '</ol>'; inOl = false; }}
              if (!inUl) {{ htmlOut += '<ul dir="auto">'; inUl = true; }}
              htmlOut += `<li>${{renderInlineMd(trimmed.replace(/^[-*•]\\s+/, ''))}}</li>`;
            }} else if (/^\\d+[.)]\\s+/.test(trimmed)) {{
              if (inUl) {{ htmlOut += '</ul>'; inUl = false; }}
              if (!inOl) {{ htmlOut += '<ol dir="auto">'; inOl = true; }}
              htmlOut += `<li>${{renderInlineMd(trimmed.replace(/^\\d+[.)]\\s+/, ''))}}</li>`;
            }} else {{
              closeLists();
              htmlOut += `<p dir="auto">${{renderInlineMd(trimmed)}}</p>`;
            }}
          }}
          closeLists();
        }}
        return htmlOut || '<p></p>';
      }}

      function isNearBottom() {{
        return feedEl.scrollHeight - feedEl.scrollTop - feedEl.clientHeight < 120;
      }}

      function scrollBottom(force = false) {{
        if (force || isNearBottom()) {{
          feedEl.scrollTop = feedEl.scrollHeight;
          jumpNewBtn.style.display = 'none';
        }} else {{
          jumpNewBtn.style.display = 'block';
        }}
      }}

      jumpNewBtn.addEventListener('click', () => {{
        feedEl.scrollTop = feedEl.scrollHeight;
        jumpNewBtn.style.display = 'none';
      }});

      feedEl.addEventListener('scroll', () => {{
        if (isNearBottom()) jumpNewBtn.style.display = 'none';
      }});

      function renderParticipants() {{
        stripEl.innerHTML = '';
        const list = participants.length ? participants : [ownerName];
        for (const p of list) {{
          const chip = document.createElement('span');
          chip.className = 'member-chip';
          const dot = document.createElement('span');
          dot.className = 'member-dot';
          dot.style.background = avatarColor(p);
          const lbl = document.createElement('span');
          lbl.textContent = p;
          chip.appendChild(dot);
          chip.appendChild(lbl);
          stripEl.appendChild(chip);
        }}
      }}

      function renderLockState() {{
        titleEl.textContent = roomTitle;
        if (allowContinue) {{
          liveDotEl.classList.remove('locked');
          statusTextEl.textContent = 'غرفة مشروع مشتركة • مباشرة';
          composerControls.style.display = 'flex';
          composerPill.style.display = 'flex';
          readonlyBanner.style.display = 'none';
        }} else {{
          liveDotEl.classList.add('locked');
          statusTextEl.textContent = 'محادثة مشاركة للعرض فقط';
          composerControls.style.display = 'none';
          composerPill.style.display = 'none';
          readonlyBanner.style.display = 'block';
        }}
      }}

      function createMessageElement(m, idx) {{
        const row = document.createElement('div');
        const isUser = m.role === 'user';
        row.className = 'msg-row ' + (isUser ? 'user' : 'ai');
        if (isUser) {{
          const sName = m.sender_name || (m.sender_role === 'owner' ? ownerName : 'زميل');
          const roleTag = m.is_note
            ? 'ملاحظة للفريق'
            : (m.sender_role === 'owner' ? 'منشئ الغرفة' : 'زميل');
          const col = avatarColor(sName);
          const initial = (sName.trim()[0] || 'ز').toUpperCase();
          const bubble = document.createElement('div');
          bubble.className = 'user-bubble' + (m.is_note ? ' team-note' : '');
          bubble.innerHTML = `
            <div class="sender-head">
              <span class="sender-avatar" style="background:${{col}}">${{esc(initial)}}</span>
              <span class="sender-name" style="color:${{col === '#2563EB' ? 'var(--accent)' : col}}">${{esc(sName)}}</span>
              <span class="sender-role-tag">${{esc(roleTag)}}</span>
              <span class="msg-time">${{esc(formatTime(m.created_at))}}</span>
            </div>
            <div dir="auto" style="white-space:pre-wrap;">${{esc(m.content || '')}}</div>
          `;
          row.appendChild(bubble);
        }} else {{
          const card = document.createElement('div');
          card.className = 'ai-card';
          const replyTag = m.reply_to_name
            ? `<span class="ai-reply-for">ردّاً على: ${{esc(m.reply_to_name)}}</span>`
            : '';
          card.innerHTML = `
            <div class="ai-head">
              <div class="ai-badge">
                <img src="{logo_url}" alt="Tobi" style="width:22px;height:22px;border-radius:7px;object-fit:cover;" onerror="this.style.display='none'" />
                <span>توبي • Tobi</span>
                <span style="width:6px;height:6px;border-radius:50%;background:var(--green);display:inline-block;"></span>
              </div>
              ${{replyTag}}
              <span class="msg-time">${{esc(formatTime(m.created_at))}}</span>
            </div>
            <div class="md-body">${{renderMarkdown(m.content || '')}}</div>
            <div class="ai-actions">
              <button type="button" class="chip-btn" data-copy-msg="${{idx}}">📋 نسخ الإجابة</button>
              ${{allowContinue ? `<button type="button" class="chip-btn" data-followup-msg="${{idx}}">↩ متابعة هذه النقطة</button>` : ''}}
            </div>
          `;
          row.appendChild(card);
        }}
        return row;
      }}

      function renderAllMessages(scrollForce = false) {{
        const wasNear = isNearBottom();
        feedEl.innerHTML = '';
        messages.forEach((m, idx) => feedEl.appendChild(createMessageElement(m, idx)));
        if (pendingUserBubble) feedEl.appendChild(pendingUserBubble);
        if (streamingNode) feedEl.appendChild(streamingNode);
        scrollBottom(scrollForce || wasNear);
      }}

      feedEl.addEventListener('click', async (ev) => {{
        const target = ev.target.closest('button');
        if (!target) return;
        const copyCodeId = target.getAttribute('data-copy-target');
        if (copyCodeId) {{
          const el = document.getElementById(copyCodeId);
          if (el) {{
            await navigator.clipboard.writeText(el.textContent || '');
            target.textContent = '✓ تم النسخ';
            setTimeout(() => {{ target.textContent = 'نسخ الكود'; }}, 1500);
          }}
          return;
        }}
        const copyIdx = target.getAttribute('data-copy-msg');
        if (copyIdx !== null) {{
          const m = messages[Number(copyIdx)];
          if (m) {{
            await navigator.clipboard.writeText(m.content || '');
            target.textContent = '✓ تم النسخ';
            setTimeout(() => {{ target.textContent = '📋 نسخ الإجابة'; }}, 1500);
          }}
          return;
        }}
        const fuIdx = target.getAttribute('data-followup-msg');
        if (fuIdx !== null) {{
          const m = messages[Number(fuIdx)];
          if (m) {{
            const snippet = String(m.content || '').trim().slice(0, 70).replace(/\\n/g, ' ');
            inputEl.value = `تعقيباً على النقطة («${{snippet}}...»): `;
            inputEl.focus();
            autoResize();
          }}
        }}
      }});

      renderParticipants();
      renderLockState();
      renderAllMessages(true);

      function showError(msg) {{
        errorBanner.textContent = msg;
        errorBanner.style.display = msg ? 'block' : 'none';
      }}

      // Composer toggles
      const modeFastBtn = document.getElementById('modeFastBtn');
      const modeDeepBtn = document.getElementById('modeDeepBtn');
      const askAiBtn = document.getElementById('askAiBtn');
      const teamNoteBtn = document.getElementById('teamNoteBtn');

      modeFastBtn.addEventListener('click', () => {{
        mode = 'fast';
        modeFastBtn.classList.add('active');
        modeDeepBtn.classList.remove('active');
      }});
      modeDeepBtn.addEventListener('click', () => {{
        mode = 'deep';
        modeDeepBtn.classList.add('active');
        modeFastBtn.classList.remove('active');
      }});
      askAiBtn.addEventListener('click', () => {{
        askAi = true;
        askAiBtn.classList.add('active');
        teamNoteBtn.classList.remove('active');
        inputEl.placeholder = 'اكتب سؤالك لتوبي أو أضف فكرة فوق كلام زميلك...';
      }});
      teamNoteBtn.addEventListener('click', () => {{
        askAi = false;
        teamNoteBtn.classList.add('active');
        askAiBtn.classList.remove('active');
        inputEl.placeholder = 'اكتب ملاحظة مباشرة لزميلك داخل نفس الجلسة...';
      }});

      function autoResize() {{
        inputEl.style.height = 'auto';
        inputEl.style.height = Math.min(inputEl.scrollHeight, 140) + 'px';
      }}
      inputEl.addEventListener('input', autoResize);
      inputEl.addEventListener('keydown', (e) => {{
        if (e.key === 'Enter' && !e.shiftKey && window.innerWidth > 720) {{
          e.preventDefault();
          sendMessage();
        }}
      }});
      sendBtn.addEventListener('click', sendMessage);

      // Modals
      const nameModal = document.getElementById('nameModal');
      const nameInput = document.getElementById('nameInput');
      document.getElementById('nameBtn').addEventListener('click', () => {{
        nameInput.value = myName;
        nameModal.classList.add('open');
        setTimeout(() => nameInput.focus(), 40);
      }});
      document.getElementById('closeNameBtn').addEventListener('click', () => nameModal.classList.remove('open'));
      document.getElementById('saveNameBtn').addEventListener('click', () => {{
        const val = nameInput.value.trim();
        myName = val;
        if (val) localStorage.setItem(STORAGE_NAME, val);
        else localStorage.removeItem(STORAGE_NAME);
        updateNameUi();
        nameModal.classList.remove('open');
      }});

      const qrModal = document.getElementById('qrModal');
      document.getElementById('qrBtn').addEventListener('click', () => qrModal.classList.add('open'));
      document.getElementById('closeQrBtn').addEventListener('click', () => qrModal.classList.remove('open'));
      document.getElementById('copyShareBtn').addEventListener('click', async () => {{
        await navigator.clipboard.writeText(INIT.share_url);
        const btn = document.getElementById('copyShareBtn');
        btn.textContent = '✓ تم نسخ الرابط!';
        setTimeout(() => {{ btn.textContent = '📋 نسخ الرابط'; }}, 1800);
      }});
      [nameModal, qrModal].forEach((m) => {{
        m.addEventListener('click', (e) => {{
          if (e.target === m) m.classList.remove('open');
        }});
      }});

      async function pollRoom() {{
        if (isSending || document.visibilityState === 'hidden') return;
        try {{
          const res = await fetch('/shared/' + encodeURIComponent(TOKEN) + '?poll=1', {{ cache: 'no-store' }});
          if (!res.ok) return;
          const data = await res.json();
          const incomingMsgs = Array.isArray(data.messages) ? data.messages : [];
          const incomingUpdated = data.updated_at || '';
          const changed =
            incomingMsgs.length !== messages.length ||
            incomingUpdated !== lastUpdated ||
            Boolean(data.allow_continue) !== allowContinue ||
            (data.title || '') !== roomTitle;
          if (!changed) return;
          roomTitle = data.title || roomTitle;
          ownerName = data.owner_name || ownerName;
          allowContinue = Boolean(data.allow_continue);
          messages = incomingMsgs;
          participants = Array.isArray(data.participants) ? data.participants : participants;
          lastUpdated = incomingUpdated;
          renderParticipants();
          renderLockState();
          renderAllMessages(false);
        }} catch (_) {{}}
      }}

      setInterval(pollRoom, 3000);
      document.addEventListener('visibilitychange', () => {{
        if (document.visibilityState === 'visible') pollRoom();
      }});

      async function sendMessage() {{
        const text = inputEl.value.trim();
        if (!text || isSending || !allowContinue) return;
        if (!myName) {{
          const picked = window.prompt('اكتب اسمك ليظهر أمام زميلك وتوبي (اختياري):', 'زميل');
          if (picked && picked.trim()) {{
            myName = picked.trim().slice(0, 40);
            localStorage.setItem(STORAGE_NAME, myName);
            updateNameUi();
          }}
        }}
        const sender = myName || 'زميل';
        showError('');
        isSending = true;
        sendBtn.disabled = true;
        inputEl.value = '';
        autoResize();

        pendingUserBubble = createMessageElement({{
          role: 'user',
          content: text,
          sender_name: sender,
          sender_role: 'collaborator',
          is_note: !askAi,
          created_at: new Date().toISOString(),
        }}, messages.length);
        feedEl.appendChild(pendingUserBubble);

        if (askAi) {{
          streamingNode = document.createElement('div');
          streamingNode.className = 'msg-row ai';
          streamingNode.innerHTML = `
            <div class="ai-card">
              <div class="ai-head">
                <div class="ai-badge">
                  <img src="{logo_url}" alt="Tobi" style="width:22px;height:22px;border-radius:7px;object-fit:cover;" onerror="this.style.display='none'" />
                  <span>توبي يكتب مباشرة...</span>
                </div>
                <span class="ai-reply-for">ردّاً على: ${{esc(sender)}}</span>
              </div>
              <div class="md-body" id="streamBody"><div class="thinking-dots"><span></span><span></span><span></span></div></div>
            </div>
          `;
          feedEl.appendChild(streamingNode);
        }}
        scrollBottom(true);

        const payload = {{
          message: text,
          sender_name: sender,
          sender_id: clientId,
          mode,
          ask_ai: askAi,
          translationLanguage: 'Arabic',
        }};

        try {{
          if (!askAi) {{
            const res = await fetch('/shared/' + encodeURIComponent(TOKEN) + '/messages', {{
              method: 'POST',
              headers: {{ 'Content-Type': 'application/json' }},
              body: JSON.stringify(payload),
            }});
            const data = await res.json();
            if (!res.ok) throw new Error(data.detail || 'تعذر إرسال الرسالة');
            messages = Array.isArray(data.messages) ? data.messages : messages;
            participants = Array.isArray(data.participants) ? data.participants : participants;
            lastUpdated = data.updated_at || lastUpdated;
          }} else {{
            const res = await fetch('/shared/' + encodeURIComponent(TOKEN) + '/messages/stream', {{
              method: 'POST',
              headers: {{ 'Content-Type': 'application/json', 'Accept': 'text/event-stream' }},
              body: JSON.stringify(payload),
            }});
            if (!res.ok || !res.body) {{
              let errText = 'تعذر الاتصال بالخادم';
              try {{ const j = await res.json(); errText = j.detail || errText; }} catch (_) {{}}
              throw new Error(errText);
            }}
            const reader = res.body.getReader();
            const decoder = new TextDecoder();
            let buf = '';
            let streamed = '';
            let doneData = null;
            const streamBody = document.getElementById('streamBody');

            const processBlock = (rawEvt) => {{
              const lines = rawEvt.split('\\n');
              let evtName = 'message';
              const dataLines = [];
              for (const ln of lines) {{
                if (ln.startsWith('event:')) evtName = ln.slice(6).trim();
                else if (ln.startsWith('data:')) dataLines.push(ln.slice(5).trim());
              }}
              if (!dataLines.length) return;
              let obj = {{}};
              try {{ obj = JSON.parse(dataLines.join('\\n')); }} catch (_) {{}}
              if (evtName === 'delta' && obj.token) {{
                streamed += obj.token;
                if (streamBody) streamBody.innerHTML = renderMarkdown(streamed + ' ▋');
                scrollBottom(false);
              }} else if (evtName === 'error') {{
                throw new Error(obj.message || 'حدث خطأ أثناء توليد الرد');
              }} else if (evtName === 'done') {{
                doneData = obj;
              }}
            }};

            while (true) {{
              const {{ value, done }} = await reader.read();
              if (done) break;
              buf += decoder.decode(value, {{ stream: true }});
              let sep;
              while ((sep = buf.indexOf('\\n\\n')) !== -1) {{
                const rawEvt = buf.slice(0, sep);
                buf = buf.slice(sep + 2);
                processBlock(rawEvt);
              }}
            }}
            if (buf.trim()) processBlock(buf);

            if (doneData && Array.isArray(doneData.messages)) {{
              messages = doneData.messages;
              participants = Array.isArray(doneData.participants) ? doneData.participants : participants;
              lastUpdated = doneData.updated_at || lastUpdated;
            }} else {{
              await pollRoomNow();
            }}
          }}
        }} catch (err) {{
          showError(err && err.message ? err.message : 'تعذر إرسال الرسالة، حاول مجدداً.');
          inputEl.value = text;
          autoResize();
        }} finally {{
          pendingUserBubble = null;
          streamingNode = null;
          isSending = false;
          sendBtn.disabled = false;
          renderParticipants();
          renderAllMessages(true);
        }}
      }}

      async function pollRoomNow() {{
        try {{
          const res = await fetch('/shared/' + encodeURIComponent(TOKEN) + '?poll=1', {{ cache: 'no-store' }});
          if (!res.ok) return;
          const data = await res.json();
          if (Array.isArray(data.messages)) messages = data.messages;
          if (Array.isArray(data.participants)) participants = data.participants;
          if (data.updated_at) lastUpdated = data.updated_at;
        }} catch (_) {{}}
      }}
    }})();
  </script>
</body>
</html>"""
