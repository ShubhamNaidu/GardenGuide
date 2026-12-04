# Garden Guide — Flutter app + AI backend (learning project)

> **Status (Dec 2026): finished at Phase 4.** Phases 0-4 are the final scope for now. Phases 5-10 below are kept as ideas for later and are not planned work. The AI runs on Gemini's free tier instead of Claude, and development moved to a Mac; the rest of this file is the original plan.

## Context
A beginner gardener's app: a login, a camera that analyses plant photos, a "My Plants" list (name, maturity, health, actions to take), a plant catalog, and a chatbot. The real goal is learning: LLM calls, multimodal input, structured outputs, tool use, agents, MCP, RAG, multi-agent setups, classic ML and evals. Each phase below adds one concept and leaves the app runnable.

**Decisions made:** Python + FastAPI backend · own email/password + JWT login · Claude vision first, then the Pl@ntNet species-ID API, then our own trained model · agent loop written by hand (no Managed Agents) · **Android + iOS from one Flutter codebase** (platform specifics have their own section below).

**Current machine state:** `C:\Users\Shubham\Projects` is empty. Android Studio and the Android SDK are installed. Flutter, Git, Python and uv are **not** installed (`python` is only the Microsoft Store alias). This is a Windows PC, so iOS builds need a Mac or cloud macOS CI (see "iOS dev loop").

## Architecture
```
Flutter app (Android + iOS)                FastAPI backend (Python)                    Outside services
─────────────────────                      ─────────────────────────                   ─────────────
Login ── JWT ───────────────────────────►  /auth  (bcrypt + JWT, SQLite)
My Plants / Catalog ── REST ────────────►  /plants /catalog /tasks
Camera ── multipart image + note ───────►  /analysis ── vision pipeline ─────────────►  Claude API (vision + structured output)
Chat ◄── SSE stream ────────────────────►  /chat ── agent loop (hand-written)  ──────►  Claude API (tool use)
                                                        │ MCP client (stdio, later HTTP)
                                                        ▼
                                           garden_mcp server (FastMCP)
                                             tools: catalog, my plants, care log, reminders,
                                                    care-guide RAG, weather, Pl@ntNet, own classifier
                                             resources: catalog://…, guide://…   prompts: diagnose, weekly plan
                                             (the same server also plugs into Claude Desktop / Claude Code)
```
The Anthropic API key lives only in `backend/.env`. If it were in the app, anyone could pull it out of the APK.

## Q6 — How the camera analysis works
1. **App:** the user captures a photo or picks one from the gallery, then picks "new plant" or "existing plant X" and can add a note ("leaves going yellow"). The app fixes EXIF rotation, converts iPhone HEIC photos to JPEG, and compresses to ≤1568px on the long edge at JPEG 80%, which keeps the token cost down. Then it POSTs the image as multipart to `/analysis`.
2. **Backend gathers context:** the user's location and climate, indoor/outdoor, and the plant's last analysis, care log and last-watered date. Sending history lets the AI track the trend ("better than 5 days ago").
3. **Claude vision call** through `client.messages.parse(output_format=PlantAnalysisResult)`, a Pydantic schema (structured output, so the UI never parses free text). The schema has these fields:
   `is_plant`, `image_quality_ok`, `retake_tip` · `species{common, scientific, confidence}` + `alternatives[]` · `maturity_stage` (seedling | juvenile | mature | flowering | fruiting | dormant) · `health{score 0–100, status}` · `issues[{name, visual_evidence, likelihood, severity}]` · `actions[{title, detail, category, priority, due_in_days}]` · `care_summary{water, light, humidity, temp}` · `toxicity_note` · `needs_expert`.
4. **Why it can "know":** multimodal LLMs learned visual patterns from huge image+text datasets: leaf shape, venation, variegation, chlorosis and spot patterns, pests. They combine those patterns with the context we send. **Limits:** they can't see roots or soil moisture, and their confidence isn't well calibrated. To cover that we ask for alternatives and evidence, ask the user to retake the photo when it's poor, and measure accuracy with evals (Phase 9).
5. **Getting more reliable over time:** Phase 6 adds **Pl@ntNet** species candidates with real probabilities as extra context. Phase 8 adds **our own leaf-disease classifier**. The LLM then weighs the evidence from all of them ("ensemble + reasoning").
6. **Result screen:** species and confidence, a health gauge, issues, and an action checklist. "Save" creates or updates the plant, and its actions become `CareTask`s. "Ask Garden Buddy" opens the chat with this analysis already loaded.

## Q7 — How the chatbot works ("Garden Buddy")
- The LLM itself understands what the user means, so there's no separate NLU layer. We make its answers good with: a system prompt (beginner-friendly tone, short numbered steps, ask "which plant?" when it's ambiguous, ask for a photo when a visual check is needed, safety notes on pets/toxicity/pesticides), injected context (user profile and a plant-list summary), and **tools** to look up real data.
- **Hand-written agent loop** (`backend/app/ai/agent/loop.py`): call Claude with the tools → if `stop_reason == "tool_use"`, run each tool through MCP → append **all** `tool_result`s in one user message → repeat until `end_turn`. It has a max-iterations guard, sends `is_error` results when a tool fails, handles `refusal`/`max_tokens`, and appends `response.content` unchanged (thinking blocks must be passed back).
- **Example trace:** "my basil leaves are yellow" → `list_my_plants` → `get_plant_history` → `search_care_guides("basil yellow leaves")` → `get_weather` → the agent replies with 3 steps and offers a fertilize reminder → the user taps Confirm → `create_reminder`. Write tools need confirmation in the UI (human-in-the-loop).
- **Streaming:** SSE events `text_delta | tool_started | tool_finished | done`. Flutter shows "Checking your plants…" chips live.
- **Memory:** sessions and messages (full content blocks as JSON) are stored in the DB. The chat can also take an attached photo.
- **Security lesson:** the MCP bridge hides `user_id` from the tool schemas Claude sees and fills in the logged-in user's id itself. The model should never pick security-sensitive parameters.

## AI concept map (Q8)
| Concept | Where in the app | Phase |
|---|---|---|
| LLM call, tokens, system prompt, cost | catalog "recommend for me", analysis | 3 |
| Multimodal vision + structured outputs | camera analysis → UI cards and DB | 3 |
| Tool use / function calling, agent loop, streaming, memory, prompt caching | Garden Buddy chat | 4 |
| MCP: server/client/host, tools/resources/prompts, stdio vs HTTP transport | `garden_mcp` server, backend as MCP client | 5 |
| Embeddings, vector search, RAG, grounding with specialist APIs | care-guide search, Pl@ntNet, weather | 6 |
| Workflows (routing/chaining), multi-agent, guardrails, SDK Tool Runner vs own loop | router + specialist sub-agents | 7 |
| Classic ML: transfer learning, train/val/test, domain shift, ONNX | own leaf-disease classifier | 8 |
| Evals, LLM-as-judge, token/cost observability | eval set and dashboard | 9 |

Each phase also writes a short `docs/learning/NN-<concept>.md` explaining the concept in plain words, with links to the code.

## Repo layout — `C:\Users\Shubham\Projects\garden_guide\`
```
app/          Flutter (Riverpod, go_router, dio, flutter_secure_storage, image_picker, camera, flutter_image_compress, markdown renderer)
  lib/core/ (api_client + token-refresh interceptor, secure storage, theme)   lib/app/router.dart (auth redirect)
  lib/features/{auth, home, plants, camera, catalog, chat, profile}/
backend/      FastAPI, uv, SQLModel + SQLite, anthropic SDK, mcp SDK, chromadb + sentence-transformers
  app/{main, config, db, models}.py  app/auth/  app/routers/{plants, analysis, catalog, chat}.py
  app/ai/{client.py, schemas.py, vision.py, prompts/*.md, agent/loop.py, agent/mcp_bridge.py, rag/}
  seed/catalog.json (~50 beginner plants)   tests/   .env.example
mcp_server/   garden_mcp (FastMCP) — shares the backend's SQLite DB
knowledge/    original care-guide markdown files (watering, light, soil, pests, diseases, repotting…) for RAG
ml/           Phase 8 training notebook (Colab) + export script → models/leaf_disease.onnx
evals/        labeled test photos + eval runner
docs/learning/
```
**Bottom tab bar:** Home (today's tasks, weather tip) · My Plants · **Camera** (center button) · Catalog · Chat. Profile sits behind the avatar in the app bar.

**Data model:** `User` (email, password_hash, location, climate, has_pets, experience) · `Plant` (nickname, species, catalog_id, indoor/outdoor, maturity_stage, health_score/status, last_watered_at, photo) · `PlantAnalysis` (image_path, note, result_json, model, tokens) · `CareTask` (title, category, priority, due_at, done_at, source ai|user) · `CareEvent` (watered/fertilized/repotted…) · `CatalogPlant` (difficulty, light, water_every_days, humidity, temp, pet_safe, indoor/outdoor, edible, size, tips, common_problems) · `ChatSession` / `ChatMessage`.

**Catalog extras (my suggestions):** filters (beginner-friendly, light level, pet-safe, air-purifying, edible herbs/veg, small space); an AI "Recommend for me" quiz (sunlight hours, balcony/indoor, pets, time available → structured picks); "what to plant this month" for the user's region; "Add to my garden" from any catalog plant.
**App extras:** care reminders with local notifications, a plant timeline (photo history + health trend chart), and weather-aware tips ("rain tomorrow, skip watering the balcony plants").

## Android + iOS specifics
| Area | Android | iOS |
|---|---|---|
| Project setup | `flutter create --platforms=android,ios`; minSdk 24, latest targetSdk | min iOS 15 (Podfile + Xcode project); CocoaPods runs on a Mac or in CI |
| Camera and gallery permissions | `CAMERA` in AndroidManifest; the gallery uses the Android Photo Picker, so no storage permission is needed | `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` in Info.plist (the app crashes without them); camera uses `enableAudio: false` |
| Photo format | JPEG | HEIC by default → converted to JPEG on device; EXIF rotation fixed on both platforms |
| Reaching the dev backend | `adb reverse tcp:8000 tcp:8000`; cleartext HTTP allowed only in a **debug-only** network-security-config | no adb: use the PC's LAN IP (`NSLocalNetworkUsageDescription` + ATS `NSAllowsLocalNetworking`, debug only) or an HTTPS tunnel (cloudflared). Release builds are HTTPS-only on both |
| API base URL per environment | `--dart-define=API_BASE_URL=…` | same |
| Token storage | flutter_secure_storage → Android Keystore | Keychain, which **survives app reinstall**, so the app clears it on first launch |
| Reminders (local notifications) | `POST_NOTIFICATIONS` runtime permission (Android 13+), a notification channel, inexact scheduling (exact alarms are restricted on 14+) | permission asked at the first reminder; iOS allows only 64 pending notifications, so we schedule just the next few |
| Chat streaming (SSE) | the stream drops when the app is backgrounded; on resume the app reloads the session from the server | same, and iOS suspends apps sooner |
| UI feel | Material 3 | the same Material 3 design with iOS touches: swipe-back (Cupertino page transitions), `.adaptive` switches and dialogs, safe areas for the notch and home indicator |
| On-device ML (Phase 8 stretch) | TFLite with GPU/NNAPI delegate | TFLite with Metal / Core ML delegate |
| Store requirements | Play Console ($25 one-time), signed AAB, Data safety form | Apple Developer Program ($99/yr), `PrivacyInfo.xcprivacy` privacy manifest, privacy labels, **in-app account deletion required** (we add `DELETE /me` and a Profile button). Sign in with Apple isn't required because we only offer email/password |
| Both stores | app icon and splash screen generated for both (flutter_launcher_icons, flutter_native_splash); a privacy policy saying photos are sent to an AI provider | |

**iOS dev loop:** Windows can't run Xcode or the iOS Simulator. Day-to-day work happens on the Android phone. For iOS there are two options: **(a) a Mac**, where `flutter run` works on the Simulator or an iPhone, or **(b) cloud macOS CI** (Codemagic free tier or GitHub Actions macOS runners), which builds the app and sends it to **TestFlight** on your iPhone (needs the Apple Developer account). The iOS config (Info.plist keys, Podfile, bundle id) is set up correctly from Phase 1. We do a first iOS build check at the end of Phase 3, because the camera is the riskiest platform-specific feature, and another at Phase 10.

## Claude API details (current API, verified against the SDK reference)
- Model is set through the `CLAUDE_MODEL` env var, default `claude-opus-5-5`. Effort is set explicitly in `output_config` (its default is `medium`): analysis `medium`, chat `low`. We'll tune both with evals.
- Opus 5.5 always thinks: no `budget_tokens` and no `thinking: disabled` (both return a 400). Forced `tool_choice` isn't allowed, so we use structured outputs or `auto` + `strict: true` tools instead. No assistant prefill.
- Server-side refusal fallbacks (`server-side-fallback-2026-07-01`, `fallbacks: "default"`) are on by default; check `stop_reason` before reading content.
- Prompt caching: the system prompt and tool list stay stable and get a cache breakpoint. We check `usage.cache_read_input_tokens`.
- Images are sent as base64 `image` blocks. Phase 5 MCP: the backend uses the `mcp` Python SDK `ClientSession` directly (the API's `mcp_servers` connector needs a public URL, so it's for later when deployed).

## Phases (I build and verify each one; you run it on your phone before we move on)
0. **Machine setup:** install Git, Python 3.12 and uv via `winget` (with your OK), plus the Flutter SDK (stable) and its PATH entry; `flutter doctor`; Android phone with USB debugging; Anthropic API key in `backend/.env` (gitignored). `git init` the repo. For iOS: decide between a Mac and cloud CI, and get an Apple Developer account when you're ready to test on an iPhone.
1. **Skeleton + auth:** FastAPI `/auth/register|login|refresh`, `/me`, `DELETE /me`; Flutter app created for Android + iOS (bundle id / applicationId, min versions, Info.plist and Manifest keys, debug-only network configs), login/register screens, secure token storage, auth-redirect router, 5-tab shell. The Android phone reaches the backend via `adb reverse tcp:8000 tcp:8000`.
2. **My Plants + Catalog (no AI yet):** plant CRUD, catalog seed and filters, detail screens, "add to my garden", tasks, care events.
3. **Camera + vision analysis:** camera screen, permission handling (including "denied → open Settings") on both platforms, HEIC/rotation/compression, `/analysis`, `PlantAnalysisResult`, result screen, save → plant + tasks. "Recommend for me" quiz. **First iOS build check** (Mac or CI → TestFlight).
4. **Garden Buddy v1:** hand-written agent loop with plain Python-function tools, SSE streaming, chat UI with tool chips and photo attach, chat sessions saved to DB, prompt caching.

**Out of scope for now (ideas for later):**

5. **MCP:** move the tools into `garden_mcp` (tools + resources + prompts), make the backend an MCP client over stdio (long-lived session in the FastAPI lifespan), then switch to streamable HTTP. Connect the same server to Claude Code / Claude Desktop to see that one server works with any MCP client.
6. **RAG + specialists:** chunk and embed `knowledge/` (local `all-MiniLM-L6-v2` + Chroma) → `search_care_guides` tool with cited sources; `identify_species` (Pl@ntNet, free API key), `get_weather` (Open-Meteo, no key). Feed Pl@ntNet candidates into the vision pipeline.
7. **Multi-agent + guardrails:** router → specialist sub-agents (Diagnosis, Care Planner, Catalog Advisor) as agents-as-tools; confirmation step for write tools; rewrite one agent with the SDK Tool Runner + `async_mcp_tool` to compare it with our own loop.
8. **Own model:** fine-tune EfficientNet-B0/MobileNetV3 on PlantVillage (+ PlantDoc for real-world photos) in Google Colab (free GPU); look at the confusion matrix and domain shift; export to ONNX → `classify_leaf_disease` MCP tool via onnxruntime. Stretch goal: TFLite on-device in Flutter.
9. **Evals + observability:** 30–50 labeled photos → species top-1/top-3 accuracy and health agreement; LLM-as-judge rubric for advice quality; log tokens and cost per request; compare prompts and effort levels.
10. **Deploy + release on both stores:** deploy the backend over HTTPS (e.g. Render / Fly.io + Postgres), which also lets the Claude API's `mcp_servers` connector reach the MCP server; release builds use `--dart-define=API_BASE_URL`; Android signed AAB → Play internal testing; iOS → TestFlight; privacy policy, Play Data safety form, App Store privacy labels and privacy manifest, store listings.

## Verification
- **Backend:** `uv run pytest` covers auth, CRUD, analysis with a mocked Claude client, the agent loop with a fake client, and MCP tools via an in-memory MCP client. `uv run fastapi dev` + Swagger at `/docs`.
- **MCP:** `claude mcp add garden …` in Claude Code, then call the tools; MCP Inspector if Node is installed later.
- **Flutter:** `flutter analyze`, `flutter test` (widget tests for login, tabs, result screen), `flutter run` on the Android phone.
- **iOS:** build on a Mac or in CI → Simulator or TestFlight on an iPhone. Check: camera and photo permission prompts appear with our text, HEIC photos analyse correctly, login survives an app restart (Keychain), reminders fire, the swipe-back gesture works, and nothing is hidden behind the notch or home indicator.
- **End to end:** register → login → photograph a real plant → see species, health and actions → save → it appears in My Plants with tasks → chat "how's my monstera?" shows tool chips and an answer that uses the saved analysis → confirm a reminder → it shows on Home.
