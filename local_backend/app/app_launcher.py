from __future__ import annotations

import json
import os
import re
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Any
from urllib.parse import quote_plus


@dataclass(frozen=True)
class AppTarget:
    id: str
    label_ar: str
    url: str | None
    android_packages: tuple[str, ...]
    windows_executables: tuple[str, ...]
    aliases: tuple[str, ...]
    search_url_template: str | None = None


_KNOWN_TARGETS: tuple[AppTarget, ...] = (
    AppTarget(
        id="youtube",
        label_ar="يوتيوب",
        url="https://www.youtube.com",
        android_packages=("com.google.android.youtube",),
        windows_executables=(),
        aliases=("youtube", "يوتيوب", "اليوتيوب", "اليوتوب", "يوتوب", "yt"),
        search_url_template="https://www.youtube.com/results?search_query={query}",
    ),
    AppTarget(
        id="google",
        label_ar="جوجل",
        url="https://www.google.com",
        android_packages=("com.android.chrome", "com.google.android.googlequicksearchbox"),
        windows_executables=(),
        aliases=("google", "قوقل", "جوجل", "غوغل", "بحث جوجل"),
        search_url_template="https://www.google.com/search?q={query}",
    ),
    AppTarget(
        id="whatsapp",
        label_ar="واتساب",
        url="https://web.whatsapp.com",
        android_packages=("com.whatsapp", "com.whatsapp.w4b"),
        windows_executables=(),
        aliases=("whatsapp", "واتساب", "الواتساب", "واتس", "الواتس", "وتساب"),
    ),
    AppTarget(
        id="facebook",
        label_ar="فيسبوك",
        url="https://www.facebook.com",
        android_packages=("com.facebook.katana", "com.facebook.lite"),
        windows_executables=(),
        aliases=("facebook", "فيسبوك", "الفيسبوك", "الفيس", "فيس بوك"),
    ),
    AppTarget(
        id="instagram",
        label_ar="إنستغرام",
        url="https://www.instagram.com",
        android_packages=("com.instagram.android",),
        windows_executables=(),
        aliases=("instagram", "انستغرام", "إنستغرام", "انستقرام", "انستا", "الانستا"),
    ),
    AppTarget(
        id="tiktok",
        label_ar="تيك توك",
        url="https://www.tiktok.com",
        android_packages=("com.zhiliaoapp.musically", "com.ss.android.ugc.trill"),
        windows_executables=(),
        aliases=("tiktok", "تيك توك", "تيكتوك", "التيك توك"),
    ),
    AppTarget(
        id="telegram",
        label_ar="تليجرام",
        url="https://web.telegram.org",
        android_packages=("org.telegram.messenger",),
        windows_executables=(),
        aliases=("telegram", "تليجرام", "تلغرام", "التليجرام", "تليغرام"),
    ),
    AppTarget(
        id="x",
        label_ar="منصة إكس (تويتر)",
        url="https://x.com",
        android_packages=("com.twitter.android",),
        windows_executables=(),
        aliases=("twitter", "x", "تويتر", "اكس", "إكس"),
    ),
    AppTarget(
        id="maps",
        label_ar="خرائط جوجل",
        url="https://maps.google.com",
        android_packages=("com.google.android.apps.maps",),
        windows_executables=(),
        aliases=("maps", "google maps", "الخرائط", "خرائط", "خرائط جوجل", "مابس"),
        search_url_template="https://www.google.com/maps/search/{query}",
    ),
    AppTarget(
        id="gmail",
        label_ar="جيميل",
        url="https://mail.google.com",
        android_packages=("com.google.android.gm",),
        windows_executables=(),
        aliases=("gmail", "جيميل", "الايميل", "الإيميل", "البريد"),
    ),
    AppTarget(
        id="netflix",
        label_ar="نتفلكس",
        url="https://www.netflix.com",
        android_packages=("com.netflix.mediaclient",),
        windows_executables=(),
        aliases=("netflix", "نتفلكس", "نتفليكس"),
    ),
    AppTarget(
        id="shahid",
        label_ar="شاهد",
        url="https://shahid.mbc.net",
        android_packages=("net.mbc.shahid",),
        windows_executables=(),
        aliases=("shahid", "شاهد"),
    ),
    AppTarget(
        id="spotify",
        label_ar="سبوتيفاي",
        url="https://open.spotify.com",
        android_packages=("com.spotify.music",),
        windows_executables=(),
        aliases=("spotify", "سبوتيفاي", "سبوتيفي"),
        search_url_template="https://open.spotify.com/search/{query}",
    ),
    AppTarget(
        id="github",
        label_ar="جيت هاب",
        url="https://github.com",
        android_packages=("com.github.android",),
        windows_executables=(),
        aliases=("github", "جيت هاب", "جيتهوب"),
    ),
    AppTarget(
        id="chatgpt",
        label_ar="ChatGPT",
        url="https://chatgpt.com",
        android_packages=("com.openai.chatgpt",),
        windows_executables=(),
        aliases=("chatgpt", "شات جي بي تي"),
    ),
    AppTarget(
        id="snapchat",
        label_ar="سناب شات",
        url="https://web.snapchat.com",
        android_packages=("com.snapchat.android",),
        windows_executables=(),
        aliases=("snapchat", "سناب", "سناب شات", "السناب"),
    ),
    AppTarget(
        id="notepad",
        label_ar="المفكرة (Notepad)",
        url=None,
        android_packages=(),
        windows_executables=("notepad.exe",),
        aliases=("notepad", "المفكرة", "مفكرة", "نوت باد", "النوت باد"),
    ),
    AppTarget(
        id="calculator",
        label_ar="الآلة الحاسبة",
        url=None,
        android_packages=("com.google.android.calculator", "com.android.calculator2"),
        windows_executables=("calc.exe",),
        aliases=("calculator", "calc", "الحاسبة", "حاسبة", "آلة حاسبة", "كالكوليتر"),
    ),
    AppTarget(
        id="paint",
        label_ar="الرسام (Paint)",
        url=None,
        android_packages=(),
        windows_executables=("mspaint.exe",),
        aliases=("paint", "mspaint", "الرسام", "رسام"),
    ),
    AppTarget(
        id="explorer",
        label_ar="مستعرض الملفات",
        url=None,
        android_packages=("com.google.android.apps.nbu.files",),
        windows_executables=("explorer.exe",),
        aliases=("explorer", "files", "الملفات", "مستعرض الملفات"),
    ),
    AppTarget(
        id="chrome",
        label_ar="متصفح كروم",
        url="https://www.google.com",
        android_packages=("com.android.chrome",),
        windows_executables=("chrome.exe", "msedge.exe"),
        aliases=("chrome", "كروم", "جوجل كروم", "المتصفح"),
    ),
)

_WINDOWS_SAFE_EXE_ALLOWLIST = {"notepad.exe", "calc.exe", "mspaint.exe", "explorer.exe"}

_OPEN_PREFIX_RE = re.compile(
    r"^\s*(?:من فضلك|لو سمحت|يا توبي|يا زول|عاوزك|دايرك|ابغى|ممكن|أبغى|لو تكرمت)?[\s،,]*"
    r"(?:تفتح\s+لي|افتح\s+لي|افتح|إفتح|تفتح|شغّل\s+لي|شغل\s+لي|شغل|شغّل|فك\s+لي|فك|"
    r"وديني\s+لـ?|ادخل\s+على|ادخل|open|launch|start|go\s+to)\s+(.+?)\s*$",
    re.IGNORECASE,
)

_SEARCH_SPLIT_RE = re.compile(
    r"\s+(?:وشغل|شغل|وابحث\s+عن|عن|على|في|for|search|and\s+play|play)\s+(.+)$",
    re.IGNORECASE,
)

_STRIP_FILLERS_RE = re.compile(
    r"^(?:تطبيق|برنامج|موقع|صفحة|منصة|التطبيق|البرنامج|الموقع|app|website|site)\s+",
    re.IGNORECASE,
)

_DOMAIN_RE = re.compile(
    r"^(?:https?://)?([a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[^\s]*)?)$",
    re.IGNORECASE,
)


def _trusted_start_menu_dirs() -> list[Path]:
    dirs: list[Path] = []
    for env_var, sub in (
        ("ProgramData", r"Microsoft\Windows\Start Menu\Programs"),
        ("APPDATA", r"Microsoft\Windows\Start Menu\Programs"),
    ):
        base = os.getenv(env_var)
        if base:
            candidate = Path(base) / sub
            if candidate.is_dir():
                dirs.append(candidate.resolve())
    return dirs


def find_windows_shortcut(app_query: str) -> Path | None:
    cleaned = re.sub(r"[^A-Za-z0-9\u0600-\u06FF\s._-]", "", app_query).strip().lower()
    if len(cleaned) < 2:
        return None
    for root in _trusted_start_menu_dirs():
        for shortcut in root.rglob("*.lnk"):
            if cleaned in shortcut.stem.lower():
                resolved = shortcut.resolve()
                if resolved.is_relative_to(root):
                    return resolved
    return None


_ARABIC_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")

_ALARM_HINT_RE = re.compile(
    r"(?:منبه|المنبه|صحيني|ذكرني|صحي|alarm|wake\s*me)",
    re.IGNORECASE,
)
_TIMER_HINT_RE = re.compile(
    r"(?:مؤقت|المؤقت|تايمر|عد\s*تنازلي|timer|countdown)",
    re.IGNORECASE,
)

_TIME_HH_MM_RE = re.compile(r"\b([0-2]?\d)\s*[:.]\s*([0-5]\d)\b")
_TIME_HOUR_ONLY_RE = re.compile(
    r"(?:الساعة|ساعة|على|في|at)\s*([0-2]?\d)(?:\s*(?:و\s*نص(?:ف)?))?",
    re.IGNORECASE,
)
_DURATION_MIN_RE = re.compile(r"(\d+)\s*(?:دقيق(?:ة|ه)|دقائق|min(?:ute)?s?)", re.IGNORECASE)
_DURATION_SEC_RE = re.compile(r"(\d+)\s*(?:ثاني(?:ة|ه)|ثواني|sec(?:ond)?s?)", re.IGNORECASE)
_DURATION_HR_RE = re.compile(r"(\d+)\s*(?:ساع(?:ة|ه)|ساعات|hour?s?)", re.IGNORECASE)

_DEVICE_CONTROLS: tuple[tuple[str, str, re.Pattern[str]], ...] = (
    (
        "open_notifications",
        "لوحة الإشعارات والستارة",
        re.compile(r"(?:نزل|انزل|افتح|اسحب)\s+(?:لي\s+)?(?:الستار[ةه]|الإشعارات|الاشعارات|شريط الإشعارات)", re.IGNORECASE),
    ),
    (
        "scroll_down",
        "التمرير للأسفل",
        re.compile(r"(?:انزل|أنزل|نزل|اسحب)\s*(?:لي\s*)?(?:ل?تحت|للأسفل|للاسفل)|scroll\s*down", re.IGNORECASE),
    ),
    (
        "scroll_up",
        "التمرير للأعلى",
        re.compile(r"(?:اطلع|أطلع|ارفع|طلع)\s*(?:لي\s*)?(?:ل?فوق|للأعلى|للاعلي|للاعلى)|scroll\s*up", re.IGNORECASE),
    ),
    (
        "back",
        "الرجوع للخلف",
        re.compile(r"^(?:يا\s*توبي\s+)?(?:رجوع|ارجع\s+ورا|ارجع\s+للخلف|go\s+back)$", re.IGNORECASE),
    ),
    (
        "home",
        "الشاشة الرئيسية",
        re.compile(r"(?:روح|ارجع|افتح|وديني)\s+(?:ل?ل?شاش[ةه]\s+الرئيسي[ةه]|الهوم|go\s+home)", re.IGNORECASE),
    ),
    (
        "recents",
        "التطبيقات المفتوحة",
        re.compile(r"(?:افتح|وريني)\s+(?:التطبيقات\s+المفتوح[ةه]|المهام\s+الاخير[ةه]|recents)", re.IGNORECASE),
    ),
    (
        "volume_up",
        "رفع الصوت",
        re.compile(r"(?:ارفع|علي|زود|زيد)\s+(?:لي\s+)?الصوت|volume\s*up", re.IGNORECASE),
    ),
    (
        "volume_down",
        "خفض الصوت",
        re.compile(r"(?:وطي|وطّي|نزل|خفض|اخفض)\s+(?:لي\s+)?الصوت|volume\s*down", re.IGNORECASE),
    ),
    (
        "volume_mute",
        "كتم الصوت",
        re.compile(r"(?:اكتم|صامت|mute)\s*(?:لي\s*)?(?:الصوت|الجهاز|الهاتف)?", re.IGNORECASE),
    ),
    (
        "inspect_screen",
        "فحص الشاشة مباشرة",
        re.compile(r"(?:شوف|اقرأ|اقرا|شنو\s+في|وش\s+في)\s+(?:لي\s+)?(?:شاشتي|الشاش[ةه]|الظاهر)|what'?s\s+on\s+screen", re.IGNORECASE),
    ),
)


def _normalize_digits(text: str) -> str:
    return text.translate(_ARABIC_DIGITS)


def resolve_alarm_or_timer_intent(message: str) -> dict[str, Any] | None:
    normalized = _normalize_digits(message.strip())
    if _TIMER_HINT_RE.search(normalized):
        total_seconds = 0
        hr_m = _DURATION_HR_RE.search(normalized)
        min_m = _DURATION_MIN_RE.search(normalized)
        sec_m = _DURATION_SEC_RE.search(normalized)
        if hr_m:
            total_seconds += int(hr_m.group(1)) * 3600
        if min_m:
            total_seconds += int(min_m.group(1)) * 60
        if sec_m:
            total_seconds += int(sec_m.group(1))
        if total_seconds <= 0:
            if "نص ساعة" in normalized or "نصف ساعة" in normalized:
                total_seconds = 1800
            elif "ربع ساعة" in normalized:
                total_seconds = 900
        if total_seconds > 0:
            mins_label = max(1, total_seconds // 60) if total_seconds >= 60 else total_seconds
            unit = "دقيقة" if total_seconds >= 60 else "ثانية"
            return {
                "type": "set_timer",
                "id": "timer",
                "label": f"مؤقت {mins_label} {unit}",
                "target": normalized,
                "seconds": min(86400, total_seconds),
                "android_packages": [],
                "supports_local": False,
            }

    if _ALARM_HINT_RE.search(normalized):
        hour: int | None = None
        minute = 0
        hm = _TIME_HH_MM_RE.search(normalized)
        if hm:
            hour = int(hm.group(1))
            minute = int(hm.group(2))
        else:
            ho = _TIME_HOUR_ONLY_RE.search(normalized)
            if ho:
                hour = int(ho.group(1))
                if "نص" in normalized or "نصف" in normalized:
                    minute = 30
                elif "ربع" in normalized:
                    minute = 15

        if hour is not None and 0 <= hour <= 24:
            is_pm = any(
                tok in normalized.lower()
                for tok in ("مساء", "مَساء", "بالليل", "العصر", "المغرب", "الظهر", "pm")
            )
            is_am = any(
                tok in normalized.lower()
                for tok in ("صباح", "الصبح", "الفجر", "am")
            )
            if hour == 24:
                hour = 0
            elif is_pm and 1 <= hour <= 11:
                hour += 12
            elif is_am and hour == 12:
                hour = 0
            formatted = f"{hour:02d}:{minute:02d}"
            return {
                "type": "set_alarm",
                "id": "alarm",
                "label": f"منبه الساعة {formatted}",
                "target": formatted,
                "hour": hour,
                "minute": minute,
                "android_packages": [],
                "supports_local": False,
            }
    return None


def resolve_device_control_intent(message: str) -> dict[str, Any] | None:
    cleaned = message.strip()
    for command, label_ar, pattern in _DEVICE_CONTROLS:
        if pattern.search(cleaned):
            return {
                "type": "device_control",
                "id": command,
                "command": command,
                "label": label_ar,
                "target": command,
                "android_packages": [],
                "supports_local": False,
            }
    return None


def resolve_device_action(message: str) -> dict[str, Any] | None:
    """Resolves alarm, timer, screen control, or app launch intents from user text."""
    return (
        resolve_alarm_or_timer_intent(message)
        or resolve_device_control_intent(message)
        or resolve_open_intent(message)
    )


def resolve_open_intent(message: str) -> dict[str, Any] | None:
    match = _OPEN_PREFIX_RE.match(message.strip())
    if not match:
        return None

    remainder = match.group(1).strip().strip("؟?!.،,\"'")
    if not remainder:
        return None

    query_text: str | None = None
    # Check if user specified both an app/site and a search/play term (e.g. "يوتيوب وشغل سورة الكهف")
    search_match = _SEARCH_SPLIT_RE.search(remainder)
    target_candidate = remainder
    if search_match:
        possible_target = _STRIP_FILLERS_RE.sub("", remainder[: search_match.start()].strip())
        possible_query = search_match.group(1).strip()
        if possible_target and possible_query:
            target_candidate = possible_target
            query_text = possible_query

    cleaned_target = _STRIP_FILLERS_RE.sub("", target_candidate).strip()
    lowered = cleaned_target.lower()

    domain_match = _DOMAIN_RE.match(cleaned_target)
    if domain_match:
        raw = domain_match.group(0)
        url = raw if raw.lower().startswith(("http://", "https://")) else f"https://{raw}"
        return {
            "type": "open_app",
            "id": "custom_url",
            "label": cleaned_target,
            "target": cleaned_target,
            "url": url,
            "android_packages": [],
            "windows_executable": None,
            "supports_local": False,
        }

    for target in _KNOWN_TARGETS:
        if any(alias == lowered or alias in lowered for alias in target.aliases):
            final_url = target.url
            label = target.label_ar
            if query_text and target.search_url_template:
                final_url = target.search_url_template.format(query=quote_plus(query_text))
                label = f"{target.label_ar} ({query_text})"
            win_exe = (
                target.windows_executables[0]
                if target.windows_executables
                else None
            )
            return {
                "type": "open_app",
                "id": target.id,
                "label": label,
                "target": cleaned_target,
                "url": final_url,
                "android_packages": list(target.android_packages),
                "windows_executable": win_exe,
                "supports_local": win_exe is not None,
            }

    shortcut = find_windows_shortcut(cleaned_target)
    search_fallback = f"https://www.google.com/search?q={quote_plus(cleaned_target)}"
    return {
        "type": "open_app",
        "id": "dynamic_app",
        "label": cleaned_target,
        "target": cleaned_target,
        "url": None if shortcut is not None else search_fallback,
        "android_packages": [],
        "windows_executable": str(shortcut) if shortcut is not None else None,
        "supports_local": shortcut is not None,
    }


def launch_safe_windows_target(target_name: str) -> tuple[bool, str]:
    cleaned = target_name.strip()
    lowered = cleaned.lower()

    exe_name: str | None = None
    if lowered in _WINDOWS_SAFE_EXE_ALLOWLIST:
        exe_name = lowered
    else:
        for item in _KNOWN_TARGETS:
            if item.id == lowered or any(alias == lowered for alias in item.aliases):
                if item.windows_executables and item.windows_executables[0] in _WINDOWS_SAFE_EXE_ALLOWLIST:
                    exe_name = item.windows_executables[0]
                    break

    if exe_name is not None:
        subprocess.Popen([exe_name], shell=False)
        return True, f"تم فتح {cleaned} على جهازك بنجاح."

    shortcut = find_windows_shortcut(cleaned)
    if shortcut is not None and hasattr(os, "startfile"):
        os.startfile(str(shortcut))  # type: ignore[attr-defined]
        return True, f"تم تشغيل تطبيق {shortcut.stem} على جهازك."

    return False, "ما لقيت التطبيق ده مثبت محلياً على الجهاز؛ تقدر تفتحه بالمتصفح أو الرابط."
