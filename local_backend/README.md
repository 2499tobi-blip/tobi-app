# Tobi Backend

FastAPI service for Groq-powered chat, optional media tools, PDF retrieval, and
accounts/chat history. Groq receives chat messages and conversation
history to generate replies; usage follows the limits and billing of your Groq
account. Accounts, bearer tokens, and chat history use local SQLite by default;
set `DATABASE_URL` to use PostgreSQL in a hosted deployment. `LOCAL_BACKEND_DATA_DIR`
controls SQLite storage and temporary media workspaces.
Ollama remains local and is used by local embeddings and other configured
features. An explicitly requested current/web search fetches DuckDuckGo's public
HTML results.

## Install and run

Requires Python 3.10+, `ffmpeg` and `ffprobe` on `PATH`. From this folder:

```powershell
Copy-Item .env.example .env
notepad .env
```

Create a key at [Groq API keys](https://console.groq.com/keys). In `.env`, replace
`PASTE_YOUR_GROQ_API_KEY_HERE` with your key on the `GROQ_API_KEY=` line; do not
add quotes. The `.env` file is git-ignored; never commit or share it.

Then install and run:

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
$env:CORS_ALLOW_ORIGINS = "http://localhost:5319,http://127.0.0.1:5319"
uvicorn app.main:app --host 127.0.0.1 --port 8000
```

The chat model defaults to `openai/gpt-oss-120b`; set `GROQ_MODEL` to override.
The backend requests high reasoning effort for complex/programming questions
and medium effort for ordinary questions to balance answer depth and latency.
The backend loads `local_backend/.env` on startup, so restart it after changing
the key or other settings.

Ollama is optional for Groq chat. PDF embeddings and any configured local AI
features still use Ollama locally (default `http://127.0.0.1:11434`). ComfyUI is
optional and only needed for workflow submission; run its local server at
`http://127.0.0.1:8188` and install/download the checkpoint, VAE, custom nodes,
and any other models required by the submitted workflow yourself. The service
does not download models. PDF indexing uses Ollama's `nomic-embed-text` model.

Optional image background removal: `pip install rembg` and set
`REMBG_MODEL_PATH` to an already downloaded local ONNX weights file (for
example, a U2-Net model). The service will not download weights. Optional
transcription: `pip install faster-whisper`,
then configure `FASTER_WHISPER_MODEL_PATH` to an already available local
faster-whisper model directory. Model discovery/downloading is not performed by
the service. The service will return a clear unsupported/dependency error if
these optional components are not ready.

Set `LOCAL_BACKEND_DATA_DIR` to choose where SQLite and safely cleaned temporary
media workspaces live. Defaults to `~/.local/share/tobi-local-backend`.
`LOCAL_BACKEND_DATABASE` can override the database file. Other settings:

| Variable | Default |
| --- | --- |
| `DATABASE_URL` | unset (uses local SQLite; set a PostgreSQL URL for hosted storage) |
| `TOBI_CHAT_PROVIDER` | `groq` |
| `GROQ_API_KEY` | unset (required for Groq chat) |
| `GROQ_MODEL` | `openai/gpt-oss-120b` |
| `GROQ_TIMEOUT_SECONDS` | `60` |
| `OLLAMA_BASE_URL` | `http://127.0.0.1:11434` |
| `OLLAMA_GENERAL_MODEL` | `qwen3:4b` |
| `OLLAMA_CODER_MODEL` | `qwen3:4b` |
| `OLLAMA_EMBED_MODEL` | `nomic-embed-text` |
| `OLLAMA_TIMEOUT_SECONDS` | `300` |
| `COMFYUI_BASE_URL` | `http://127.0.0.1:8188` |
| `FASTER_WHISPER_MODEL_PATH` | unset (transcription disabled) |
| `REMBG_MODEL_PATH` | unset (background removal disabled) |
| `CORS_ALLOW_ORIGINS` | unset (CORS disabled) |
| `TOBI_ENABLE_LOCAL_TOOLS` | `true` |
| `TOBI_ENABLE_FILE_TOOLS` | `false` |

To use local Ollama for chat instead, set `TOBI_CHAT_PROVIDER=ollama` in `.env`. Ollama and
ComfyUI URLs are restricted to loopback addresses. To access the
service from another device on a trusted LAN, bind Uvicorn to the LAN interface
and configure the host firewall and `CORS_ALLOW_ORIGINS` deliberately. When configured, CORS permits `GET`, `POST`,
and `OPTIONS` preflights with `Authorization` and `Content-Type` headers. Use TLS
and an authenticated reverse proxy if exposing it beyond a trusted network.
Passwords are stored as salted PBKDF2 hashes; bearer tokens are opaque, stored
as SHA-256 digests, and expire after 30 days. Password-reset emails are not
available in this offline service.

## Hosted chat deployment

The repository includes a Render Blueprint and Dockerfile for a free hosted
chat/account service backed by PostgreSQL. Create a Supabase project, copy its
**Session pooler** connection URL from **Connect**, and set it as `DATABASE_URL`
in Render. Also set `GROQ_API_KEY` in Render; for Flutter Web, set
`CORS_ALLOW_ORIGINS` to the exact hosted app origin. Never put either secret in
Flutter or commit them.

The Blueprint uses Render's **Free** plan, enables the cloud file tools, and
disables the local-only ComfyUI, audio, and PDF indexing routes.
Without `DATABASE_URL`, the backend falls back to local SQLite, which is not
persistent on Render Free. Render Free services sleep after inactivity, and a
first request after sleep can take about a minute. Supabase Free has database
size and inactivity limits; check the current dashboard for details. The
Supabase database starts empty; local SQLite accounts/chats are not migrated.
Image, video, and document uploads are processed for the request and are not
stored afterward. Document questions and editing send extracted document text
to Groq. Edited DOCX/XLSX/PPTX files are rebuilt with basic text content rather
than preserving original layout; edited PDFs are returned as TXT. Video
processing can be constrained by Render Free's CPU and memory limits.

Build the Flutter app with the deployed HTTPS service URL; for example:

```powershell
flutter build web --release --no-wasm-dry-run `
  --dart-define=TOBI_API_BASE_URL=https://YOUR-SERVICE.onrender.com
```

Replace the example hostname with the URL assigned by Render. Local development
continues to use `http://127.0.0.1:8000` and SQLite by default.

## API

All JSON request/response bodies use UTF-8. Interactive OpenAPI docs are at
`/docs`. Except `/health`, `/auth/register`, `/auth/login`, `/auth/guest`,
`/auth/anonymous`, and `/auth/password-reset`, routes require
`Authorization: Bearer <access_token>`; `/auth/me` is authenticated. Chat history and PDF indexes
are isolated per account/guest identity. An anonymous token can be reissued for
a device by sending a stable client-generated `device_id`.

### Auth and chats

| Method and path | Request | Response / behavior |
| --- | --- | --- |
| `POST /auth/register` | `{"email":"a@example.com","password":"at-least-8-chars","display_name":"A"}` | `201 {"access_token":"…","token_type":"bearer","expires_in":2592000,"user":{"id":"…","email":"…","display_name":"A","is_anonymous":false}}` |
| `POST /auth/login` | `{"email":"a@example.com","password":"…"}` | Same token response; invalid credentials are `401`. |
| `POST /auth/guest` | `{"device_id":"stable-client-generated-id"}` (optional; omit for a new guest) | Same token response with `user.is_anonymous: true`; reusing a device ID returns its guest account. Flutter should generate a random stable ID once per installation/device (not per launch), persist it locally, and reuse it on subsequent guest sign-ins. Retain `access_token` locally and send it as a bearer token. `/auth/anonymous` is a hidden compatibility alias. |
| `GET /auth/me` | Bearer token | `{"user":{"id":"…","email":null,"display_name":"Guest","is_anonymous":true}}` |
| `POST /auth/password-reset` | `{"email":"a@example.com"}` | `501` because email delivery is not configured. No email is sent. |
| `GET /chats?limit=50&offset=0` | Bearer token | `{"chats":[{"id":"…","title":"…","created_at":"…","updated_at":"…"}],"limit":50,"offset":0}`. Ordered by `updated_at` descending, then `id` descending. |
| `POST /chats` | `{"title":"Optional title"}` | `201 {"chat":{"id":"…","title":"…","created_at":"…","updated_at":"…"}}` |
| `GET /chats/{id}/messages?limit=100&offset=0` | Bearer token | `{"messages":[{"id":"…","role":"user","content":"…","japanese":null,"emotion":null,"created_at":"…"},{"id":"…","role":"assistant","content":"…","japanese":"…","emotion":"…","created_at":"…"}]}`. The `japanese` and `emotion` fields are nullable and are populated on assistant responses. Ordered oldest-first (`created_at`, then `id` ascending); use `offset` to page through older-to-newer records. |
| `POST /chats/{id}/messages` | `{"message":"Hi","history":[],"translationLanguage":"English"}` | `201 {"translation":"…","japanese":"…","emotion":"…"}`. Saves user and assistant messages (including assistant Japanese and emotion fields) to that user's chat. |

### AI and local media

* `GET /health` → `{"status":"ok","service":"tobi-local-backend"}`. This does
  not imply Groq/Ollama/ComfyUI/model readiness.
* `POST /chat` requires a bearer token and accepts `{"message":"…","history":[{"role":"user","content":"…"}],"translationLanguage":"Japanese"}` (history and translationLanguage optional); it returns `{"translation":"…","japanese":"…","emotion":"…"}`. This endpoint is stateless: it uses the supplied history for generation but does not read or write SQLite conversations. Use `POST /chats/{id}/messages` to persist a conversation; that endpoint builds history from the selected chat and saves one user/assistant pair. Programming-related messages route to `OLLAMA_CODER_MODEL`; other messages use `OLLAMA_GENERAL_MODEL`. The router recognizes explicit requests such as “search the web for current news” and then performs a DuckDuckGo HTML search.
* `POST /images/transform` accepts multipart `file`, `operation` (`resize`,
  `crop`, or `convert`), optional `width`/`height`, `left`/`top`/`right`/`bottom`,
  and `output_format` (`PNG`, `JPEG`, `WEBP`). Returns image bytes.
* `POST /images/remove-background` accepts multipart `file`; returns PNG bytes.
* `POST /images/comfy` accepts `{"mode":"generate","workflow":{...}}` or mode
  `edit`, where `workflow` is a ComfyUI API-format prompt graph. Returns the local
  ComfyUI queue response with its `prompt_id`; the caller supplies the workflow
  and required models.
  For edits, `POST /images/comfy/upload-image` accepts multipart `file` and
  forwards it to ComfyUI's local `/upload/image`; use the returned `name` in
  the workflow's image loader node.
* `POST /video/trim` multipart `file`, `start` and `duration` seconds; returns
  MP4. `POST /video/compress` accepts `file` and optional `crf` (18–40).
  `POST /video/extract-audio` accepts `file`, returns MP3.
  `POST /video/extract-frames` accepts `file` and optional `interval_seconds`,
  returns a ZIP of at most 100 JPEG frames.
  `POST /video/concat` accepts 2–10 multipart files named `files`, all with
  matching extensions, returns MP4. `POST /video/probe` accepts `file`, returns
  ffprobe JSON. These routes require local `ffmpeg`/`ffprobe`.
* When `TOBI_ENABLE_FILE_TOOLS=true`, `POST /documents/read` accepts multipart
  `file` and returns extracted text; `/documents/ask` also accepts `question`,
  while `/documents/edit` accepts `instruction` and returns a downloadable
  edited file. Supported extensions are PDF, DOCX, TXT, MD, CSV, XLSX, and
  PPTX. PDF files require an extractable text layer; OCR is not provided.
* `POST /pdf/upload` multipart `file` (PDF) returns `{"document_id":"…","chunks":2,"pages":3}`.
  `POST /pdf/ask` accepts `{"question":"…","document_id":"…"}` (document_id
  optional to search all of the current identity's indexed PDFs), returns
  `{"answer":"…","document_id":"…"}`. Indexes are in-memory, bounded, and lost
  when the service restarts.
* `POST /audio/transcribe` multipart `file`, optional `language`, returns
  `{"text":"…","language":"…","duration":12.3}` with local faster-whisper.

Uploads are restricted by extension and size: images 8 MiB, audio 25 MiB, video
50 MiB, and documents 15 MiB. Image processing also limits decoded dimensions;
PDF extraction/indexing limits pages/chunks. Do not expose this service directly
to untrusted networks.

## Checks

```powershell
python -m pytest
```
