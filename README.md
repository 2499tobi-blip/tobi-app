# Tobi

تطبيق Flutter بواجهة Tobi الحالية وخادم FastAPI. يمكن تشغيل الخادم محليًا للتطوير أو نشر خدمة الدردشة والحسابات مجانًا على Render مع قاعدة PostgreSQL من Supabase؛ يستخدم الدردشة Groq API، وتُرسل الرسائل وسياقها إلى Groq وتخضع لحدود أو رسوم حساب Groq. أدوات Ollama وComfyUI ومعالجة الملفات تبقى اختيارية ومحلية.

## المكونات

- `lib/`: تطبيق Flutter واتصاله بخدمة Tobi عبر عنوان قابل للضبط.
- `local_backend/`: خدمة FastAPI، حسابات محلية وقاعدة SQLite، توجيه Ollama، وواجهات محلية لمعالجة الصور والفيديو وPDF والصوت. راجع [تعليمات الخدمة](./local_backend/README.md).

## نشر خادم الدردشة مجانًا

يستخدم الإعداد المجاني Render لخدمة API وSupabase لقاعدة PostgreSQL. يجب ضبط `DATABASE_URL` في Render؛ من دونه سيعود الخادم إلى SQLite المؤقتة التي تُفقد بياناتها عند نوم Render أو إعادة النشر.

1. أنشئ مشروعًا مجانيًا في Supabase، واحفظ كلمة مرور قاعدة البيانات لنفسك.
2. من مشروع Supabase افتح **Connect**، واختر **Session pooler**، وانسخ سلسلة الاتصال. استبدل `[YOUR-PASSWORD]` بكلمة مرور قاعدة البيانات، مع ترميز الأحرف الخاصة في الرابط إن وجدت. لا ترسل السلسلة أو كلمة المرور هنا.
3. من Render أنشئ Blueprint للمستودع الخاص `tobi-app`. عند طلب المتغيرات، أدخل:
   - `DATABASE_URL`: سلسلة Session pooler من Supabase.
   - `GROQ_API_KEY`: مفتاح Groq الجديد، كقيمة سرية في Render فقط.
   - `CORS_ALLOW_ORIGINS`: أصل واجهة Flutter Web بالكامل (مثل `https://example.com`)، أو اتركه فارغًا إذا لم تستخدم الويب.
4. راجع أن خطة خدمة `tobi-api` هي **Free** ثم أنشئها. لا تُضف قرص Render ولا خطة مدفوعة.

خدمة Render المجانية تنام بعد 15 دقيقة من عدم الاستخدام، وقد يستغرق أول طلب بعدها نحو دقيقة. مشروع Supabase المجاني يوفر حتى 500MB، وقد يتوقف مؤقتًا بعد أسبوع من عدم النشاط؛ راجع حدوده الحالية في لوحة Supabase. استهلاك Groq يخضع لخطة حساب Groq وقد تكون له رسوم مستقلة. قاعدة Supabase الجديدة لا تنقل تلقائيًا الحسابات أو المحادثات الموجودة في SQLite المحلية.

بعد اكتمال النشر، انسخ رابط Render بصيغة `https://....onrender.com` وابنِ التطبيق مع تمريره:

   ```powershell
   flutter build web --release --no-wasm-dry-run `
     --dart-define=TOBI_API_BASE_URL=https://YOUR-SERVICE.onrender.com
   ```

لتطبيق Android استخدم الأمر نفسه مع `flutter build apk --release`. استبدل `YOUR-SERVICE` بالرابط الفعلي. لا تضع مفتاح Groq أو رابط قاعدة البيانات في تطبيق Flutter. يشغّل إعداد Render أدوات الصور الأساسية والفيديو والمستندات المدعومة على الخادم السحابي، إضافة إلى الدردشة والحسابات. أدوات ComfyUI وإزالة الخلفية والصوت وPDF RAG تبقى محلية وغير مفعلة في الخدمة المنشورة. الخادم لا يحتفظ بالملفات بعد انتهاء الطلب؛ السؤال أو التعديل يرسل نص المستند إلى Groq. تعديل DOCX/XLSX/PPTX ينشئ مستندًا جديدًا بسيطًا ولا يحافظ على التنسيق الأصلي، وتعديل PDF ينزّل النص الناتج كملف TXT. الخطة المجانية قد تحدّ من معالجة الفيديو.

## تشغيل الخادم محليًا للتطوير

1. أنشئ مفتاحًا من [Groq API keys](https://console.groq.com/keys). انسخ `local_backend/.env.example` إلى `local_backend/.env`، وافتح الملف بالمفكرة:

   ```powershell
   Copy-Item local_backend\.env.example local_backend\.env
   notepad local_backend\.env
   ```

   استبدل `PASTE_YOUR_GROQ_API_KEY_HERE` بمفتاحك في السطر `GROQ_API_KEY=...`، دون علامات اقتباس. لا ترسل المفتاح هنا؛ ملف `.env` مستثنى من Git.

2. شغّل الخادم:

   ```powershell
   cd local_backend
   py -m venv .venv
   .\.venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   $env:CORS_ALLOW_ORIGINS = "http://localhost:5319,http://127.0.0.1:5319"
   py -m uvicorn app.main:app --host 127.0.0.1 --port 8000
   ```

   لا تغلق نافذة الخادم؛ يقرأ المفتاح من `.env` عند بدء التشغيل.

## تشغيل Flutter

شغّل التطبيق مع عنوان الخادم:

```powershell
flutter run -d chrome --web-port=5319 --no-web-resources-cdn --dart-define=TOBI_API_BASE_URL=http://127.0.0.1:8000
```

ولإنشاء إصدار ويب يضم موارد Flutter محلياً:

```powershell
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run
```

على محاكي Android استخدم عنوان المضيف `http://10.0.2.2:8000`. لإصدار منشور، مرّر عنوان Render عبر `TOBI_API_BASE_URL` كما في الأعلى؛ عنوان `127.0.0.1` الافتراضي مخصص للتطوير المحلي.

## الاعتماديات المحلية والميزات الاختيارية

- تستخدم الدردشة Groq افتراضيًا عبر `openai/gpt-oss-120b`؛ يرفع الخادم جهد التفكير تلقائيًا للأسئلة المركبة والبرمجية. تبقى Ollama اختيارية للتضمينات وبعض الميزات المحلية؛ يمكن تغيير الدردشة إلى Ollama عبر `TOBI_CHAT_PROVIDER=ollama`.
- تتطلب معالجة الفيديو تثبيت FFmpeg وFFprobe على الخادم.
- تتطلب إزالة الخلفية تثبيت الاعتمادية الاختيارية `rembg` وتنزيل نموذجها محلياً. يتطلب توليد/تعديل الصور تشغيل ComfyUI محلياً وإعداد سير عمله.
- يعتمد تحويل الصوت على Faster-Whisper ونموذجه المحلي. يعتمد استخراج النص وRAG من PDF على المعالجة المحلية والتضمينات عبر Ollama.
- يتيح زر الإرفاق في واجهة Flutter أدوات معالجة الصور (تغيير الحجم والقص والتحويل)، والفيديو (الضغط والقص واستخراج الصوت والإطارات)، وقراءة/السؤال عن/تعديل ملفات PDF وDOCX وTXT وMD وCSV وXLSX وPPTX. حدود الرفع: الصور 8 MiB، الفيديو 50 MiB، والمستندات 15 MiB. PDF الممسوح ضوئيًا دون طبقة نصية غير مدعوم.
- لا يرسل وضع الحساب المحلي رسائل تحقق أو استعادة كلمة مرور بالبريد، ولا يستخدم تسجيل Facebook. إعادة تعيين كلمة المرور غير مدعومة دون خدمة بريد خارجية.
- لا تُنقل محادثات Firebase القديمة تلقائياً؛ صدّرها قبل إزالة المشروع إذا أردت الاحتفاظ بها.
