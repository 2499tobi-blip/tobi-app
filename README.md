# Tobi

تطبيق Flutter بواجهة Tobi الحالية وخادم FastAPI. يمكن تشغيل الخادم محليًا للتطوير أو نشر خدمة الدردشة والحسابات على Render؛ يستخدم الدردشة Groq API، وتُرسل الرسائل وسياقها إلى Groq وتخضع لحدود أو رسوم حساب Groq. تُحفظ الحسابات وسجل المحادثات في SQLite على قرص دائم بالخادم المنشور. أدوات Ollama وComfyUI ومعالجة الملفات تبقى اختيارية ومحلية.

## المكونات

- `lib/`: تطبيق Flutter واتصاله بخدمة Tobi عبر عنوان قابل للضبط.
- `local_backend/`: خدمة FastAPI، حسابات محلية وقاعدة SQLite، توجيه Ollama، وواجهات محلية لمعالجة الصور والفيديو وPDF والصوت. راجع [تعليمات الخدمة](./local_backend/README.md).

## نشر خادم الدردشة على Render

1. ارفع المشروع إلى مستودع GitHub خاص بك، ثم أنشئ Blueprint جديدًا في Render واختر المستودع. سيقرأ Render إعدادات `render.yaml` وينشئ خدمة Docker بقرص دائم للحسابات والمحادثات.
2. أضف `GROQ_API_KEY` من لوحة Render كمتغير سري. وإذا كنت ستنشر Flutter Web، اضبط `CORS_ALLOW_ORIGINS` على رابط الواجهة المنشورة بالكامل (مثل `https://example.com`).
3. بعد اكتمال النشر، انسخ رابط الخدمة بصيغة `https://....onrender.com` وابنِ التطبيق مع تمريره:

   ```powershell
   flutter build web --release --no-wasm-dry-run `
     --dart-define=TOBI_API_BASE_URL=https://YOUR-SERVICE.onrender.com
   ```

   لتطبيق Android استخدم الأمر نفسه مع `flutter build apk --release`. استبدل `YOUR-SERVICE` بالرابط الفعلي. لا تضع مفتاح Groq في تطبيق Flutter؛ يبقى سرًا في إعدادات Render.

خدمة Render والقرص الدائم ضمن الخطة المدفوعة. هذا الإعداد ينشر الدردشة والحسابات فقط؛ أدوات الفيديو والصور وPDF والصوت غير مفعلة في الخدمة المنشورة.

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

- تستخدم الدردشة Groq افتراضيًا عبر `openai/gpt-oss-120b`. تبقى Ollama اختيارية للتضمينات وبعض الميزات المحلية؛ يمكن تغيير الدردشة إلى Ollama عبر `TOBI_CHAT_PROVIDER=ollama`.
- تتطلب معالجة الفيديو تثبيت FFmpeg وFFprobe على الخادم.
- تتطلب إزالة الخلفية تثبيت الاعتمادية الاختيارية `rembg` وتنزيل نموذجها محلياً. يتطلب توليد/تعديل الصور تشغيل ComfyUI محلياً وإعداد سير عمله.
- يعتمد تحويل الصوت على Faster-Whisper ونموذجه المحلي. يعتمد استخراج النص وRAG من PDF على المعالجة المحلية والتضمينات عبر Ollama.
- واجهة Flutter الحالية تبقى كما هي ولا تحتوي عناصر رفع للصور أو الفيديو أو PDF أو الصوت؛ واجهات هذه العمليات متاحة في خدمة الخادم، ولا تظهر كأدوات داخل التطبيق إلا إذا سُمح لاحقاً بتعديل الواجهة.
- لا يرسل وضع الحساب المحلي رسائل تحقق أو استعادة كلمة مرور بالبريد، ولا يستخدم تسجيل Facebook. إعادة تعيين كلمة المرور غير مدعومة دون خدمة بريد خارجية.
- لا تُنقل محادثات Firebase القديمة تلقائياً؛ صدّرها قبل إزالة المشروع إذا أردت الاحتفاظ بها.
