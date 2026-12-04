# Garden Guide — context for Claude Code

A gardening guide for beginners: a Flutter app (**Android + iOS**) with a Python FastAPI backend that runs the AI.
The main goal is **learning** how GenAI, agents and MCP work, so the app is built in phases and each phase teaches one concept.
The full approved plan is in [docs/PLAN.md](docs/PLAN.md); the phase checklist is in [README.md](README.md).

## Status
- **Phases 0-4 are done.** Phase 4 = Garden Buddy chat on Gemini: hand-written loop (`ai/agent/loop.py`), tools (`ai/agent/tools.py`), SSE (`routers/chat.py`); writes are proposals the user confirms. Chat is Gemini-only; memory across turns is text only. Phase 2 = My Plants CRUD, a 50-plant catalog (`backend/seed/catalog.json`), care tasks and history. Phase 3 = photo check (image_picker → `POST /analysis` → Claude vision with structured output → result cards → save as plant + AI tasks) and the catalog's "Recommend for me" quiz. Backend: 58 pytest tests. App: `flutter analyze` clean, 35 tests.
- **Machine: a Mac (Apple Silicon).** Verified on the iOS Simulator, the Android emulator and the user's iPhone (`flutter run -d <device> --dart-define=API_BASE_URL=http://<mac-lan-ip>:8000`, backend started with `--host 0.0.0.0`). The project lives in `~/ShubhamNaidu/Projects/Flutter` (moved out of iCloud-synced `~/Documents`). iOS bundle id `com.ShubhamNaidu.gardenGuide`, signing team `U8897JA78Z`.
- **AI provider: Gemini free tier for now** (user decision, Dec 2026: API use isn't covered by their plans). `AI_PROVIDER=gemini|claude` in `backend/.env` selects it (`ai/provider.py`); the user adds `GEMINI_API_KEY`. Without it, AI endpoints return 503 with setup instructions. Tests always use the fake client in `backend/tests/fake_claude.py` and strip any real key.
- **The project stops at Phase 4** (user decision, Dec 2026). Phases 5-10 (MCP, RAG, multi-agent, own model, evals, deploy) are out of scope; don't start them unless the user asks.

## Decisions the user made (don't revisit without asking)
- Backend: Python 3.12 + FastAPI + SQLModel/SQLite, managed with **uv**.
- Auth: own email/password + JWT. Access token 30 min, refresh token 30 days, Argon2 via pwdlib. No Firebase/Supabase.
- Plant photo AI: Claude vision with structured output (`messages.parse` + Pydantic). It currently runs on Gemini. Pl@ntNet and our own leaf-disease model were planned for later phases and are out of scope.
- Chatbot ("Garden Buddy"): **hand-written agent loop on the Messages API** (not Managed Agents), so every step is visible. Its tools are plain Python functions; an MCP server was planned for Phase 5 and is out of scope.
- Claude model comes from the `CLAUDE_MODEL` env var, default `claude-opus-5-5`. The API key lives only in `backend/.env` and never in the app.
- Both platforms in every phase: permissions, Info.plist / AndroidManifest keys, notifications, HEIC → JPEG, and store rules. In-app account deletion (`DELETE /me`) already exists because the App Store requires it.

## How to work here
- Explain concepts plainly. The user is learning, so prefer explicit, readable code over black-box helpers.
- Finish one phase at a time, and let the user run it on their phone before starting the next.
- Each phase adds a short note in `docs/learning/NN-<concept>.md` that links to the code.
- Before committing, run `uv run pytest` in `backend/`, and `flutter analyze` + `flutter test` in `app/`.

## Layout
```
backend/app/   main.py, config.py, db.py, models.py, care.py (care rules), schemas.py, seed.py, images.py (photo normalize/store),
               ai/ (client.py: client + errors, schemas.py: structured-output models, vision.py, recommend.py, prompts/*.md),
               auth/ (security, schemas, deps, routes), routers/ (me, catalog, plants, tasks, analysis, recommend)
backend/seed/  catalog.json (50 beginner plants)
backend/tests/ pytest with an in-memory SQLite override (conftest.py)
app/lib/       app/ (router with auth redirect, shell, routes, theme), core/ (config, network, storage, widgets, time_format),
               features/{auth, home, plants, catalog, chat, camera, profile}/, each split into domain/ data/ application/ presentation/
app/test/      fakes.dart (in-memory repositories), widget + unit tests
docs/          PLAN.md, learning/
```

## Gotchas
- **Flutter 3.50+**: import Material from `package:material_ui/material_ui.dart` and Cupertino from `package:cupertino_ui/cupertino_ui.dart`. `package:flutter/material.dart` is deprecated.
- Riverpod 3 retries failed providers automatically. `authControllerProvider` turns that off with `retry: (_, _) => null`.
- go_router 18: URLs are case-sensitive. Tabs use `StatefulShellRoute.indexedStack`; the camera and profile screens sit on the root navigator.
- The Dio `AuthInterceptor` refreshes and retries through a second, interceptor-free Dio, because reusing the same Dio inside a QueuedInterceptor deadlocks. `app/test/api_client_test.dart` covers this.
- iOS: SwiftPM is enabled, so there's no Podfile. The deployment target is iOS 15; Android minSdk is 24.
- The dev backend runs at `http://127.0.0.1:8000`. Android phone: `adb reverse tcp:8000 tcp:8000`. Physical iPhone: `--dart-define=API_BASE_URL=http://<mac-lan-ip>:8000`.
- **iCloud breaks iOS builds**: `~/Documents` is synced by iCloud Drive on this Mac, and codesign rejects files carrying iCloud's extended attributes ("resource fork, Finder information, or similar detritus not allowed"). Build from a folder iCloud doesn't sync (e.g. `~/Developer/...`).
- SQLite drops time zones; columns use `UTCDateTime` (models.py) so the API always sends UTC with a `Z`. The app counts calendar days in local time (`core/time_format.dart`).
- No migrations yet: after changing a table, delete `backend/data/garden.db` (dev only). Alembic comes later. Photos live in `backend/data/uploads/<user id>/` (gitignored with `data/`).
- Claude calls use `client.beta.messages.parse(output_format=Model, output_config={"effort": ...}, betas=["server-side-fallback-2026-07-01"], fallbacks="default")` (anthropic SDK 2.x). Check `stop_reason` before trusting `parsed_output`. Opus 5.5 can't disable thinking; tune `effort` (default `medium`).
- Structured-output schemas: no `ge`/`le`/`max_length` validators (the API ignores them and they'd turn small drifts into errors); put ranges in `Field(description=...)` and clamp in code.
- Plugins with native code (image_picker, app_settings) need a full `flutter run`, not hot reload. On Android, image_picker requests the declared CAMERA permission itself.
- Bottom sheets and full-screen forms must use the root navigator (`useRootNavigator: true` / `parentNavigatorKey: _rootNavigatorKey`), or the tab bar and camera button cover them.
- **Splash screen** (`app/lib/app/splash.dart` explains it): the phone's launch screen, the Flutter intro and the splash page must look the same, with the leaf in the exact middle, and one leaf green in light and dark mode. `MainActivity.kt` and `ios/Runner/GardenGuideViewController.swift` keep the switch between them invisible. On the iOS 27 simulator the launch screen ignored asset-catalog images and colours, so it uses plain `LaunchLeaf*.png` files and a plain colour. iOS keeps a saved copy of the launch screen in the app's `Library/SplashBoard`. Reinstalling doesn't clear it, so delete that folder to see a change.

## Setting up a new machine (macOS)
1. Xcode from the App Store (run it once), Android Studio with "Android SDK Command-line Tools" ticked, then `flutter doctor --android-licenses`.
2. uv: `curl -LsSf https://astral.sh/uv/install.sh | sh` (goes to `~/.local/bin`), then `uv python install 3.12`.
3. Flutter: `git clone -b stable https://github.com/flutter/flutter.git ~/development/flutter` and add `~/development/flutter/bin` to PATH in `~/.zshrc`. No CocoaPods needed (SwiftPM).
4. Backend: `cd backend`, `uv sync`, `cp .env.example .env`, set `JWT_SECRET` (`uv run python -c "import secrets; print(secrets.token_urlsafe(48))"`). Then `uv run pytest` and `uv run fastapi dev app/main.py --host 127.0.0.1 --port 8000`.
5. App: `cd app`, `flutter pub get`, `flutter test`, then `flutter run`.
