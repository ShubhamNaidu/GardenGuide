# Garden Guide — context for Claude Code

A gardening guide for beginners: a Flutter app (**Android + iOS**) with a Python FastAPI backend that runs the AI.
The main goal is **learning** how GenAI, agents and MCP work, so the app is built in phases and each phase teaches one concept.
The full approved plan is in [docs/PLAN.md](docs/PLAN.md); the phase checklist is in [README.md](README.md).

## Status
- **Phase 0 (setup) and Phase 1 (login + 5-tab shell) are done.** Backend: 9 pytest tests pass, and a live API smoke test passed. App: `flutter analyze` is clean and 8 widget/unit tests pass.
- **Not verified yet:** an Android build on a device. The first `flutter build apk --debug` on the old PC was interrupted before it finished (the PC was too slow), and that PC also lacked the Android SDK command-line tools. iOS has never been built (no Mac yet).
- **Next: Phase 2.** My Plants CRUD, a catalog seeded from JSON (~50 beginner plants) with filters, care tasks and care events, then the matching Flutter screens.

## Decisions the user made (don't revisit without asking)
- Backend: Python 3.12 + FastAPI + SQLModel/SQLite, managed with **uv**.
- Auth: own email/password + JWT. Access token 30 min, refresh token 30 days, Argon2 via pwdlib. No Firebase/Supabase.
- Plant photo AI: Claude vision with structured output (`messages.parse` + Pydantic) first, then Pl@ntNet species-ID as an agent tool, then our own trained leaf-disease model (Colab → ONNX).
- Chatbot ("Garden Buddy"): **hand-written agent loop on the Messages API** (not Managed Agents), so every step is visible. The backend is an MCP client of our own FastMCP server (`mcp_server/`, Phase 5).
- Claude model comes from the `CLAUDE_MODEL` env var, default `claude-opus-5-5`. The API key lives only in `backend/.env` and never in the app.
- Both platforms in every phase: permissions, Info.plist / AndroidManifest keys, notifications, HEIC → JPEG, and store rules. In-app account deletion (`DELETE /me`) already exists because the App Store requires it.

## How to work here
- Explain concepts plainly. The user is learning, so prefer explicit, readable code over black-box helpers.
- Finish one phase at a time, and let the user run it on their phone before starting the next.
- Each phase adds a short note in `docs/learning/NN-<concept>.md` that links to the code.
- Before committing, run `uv run pytest` in `backend/`, and `flutter analyze` + `flutter test` in `app/`.

## Layout
```
backend/app/   main.py, config.py, db.py, models.py, auth/ (security, schemas, deps, routes), routers/me.py
backend/tests/ pytest with an in-memory SQLite override (conftest.py)
app/lib/       app/ (router with auth redirect, shell, routes, theme), core/ (config, network, storage, widgets),
               features/{auth, home, plants, catalog, chat, camera, profile}/
docs/          PLAN.md, learning/
```

## Gotchas
- **Flutter 3.50+**: import Material from `package:material_ui/material_ui.dart` and Cupertino from `package:cupertino_ui/cupertino_ui.dart`. `package:flutter/material.dart` is deprecated.
- Riverpod 3 retries failed providers automatically. `authControllerProvider` turns that off with `retry: (_, _) => null`.
- go_router 18: URLs are case-sensitive. Tabs use `StatefulShellRoute.indexedStack`; the camera and profile screens sit on the root navigator.
- The Dio `AuthInterceptor` refreshes and retries through a second, interceptor-free Dio, because reusing the same Dio inside a QueuedInterceptor deadlocks. `app/test/api_client_test.dart` covers this.
- iOS: SwiftPM is enabled, so there's no Podfile. The deployment target is iOS 15; Android minSdk is 24.
- The dev backend runs at `http://127.0.0.1:8000`. Android phone: `adb reverse tcp:8000 tcp:8000`. Physical iPhone: `--dart-define=API_BASE_URL=http://<pc-lan-ip>:8000`.

## Setting up a new machine
1. Install Git, Python 3.12, uv and Flutter stable, plus Android Studio with "Android SDK Command-line Tools" ticked, then run `flutter doctor --android-licenses`.
2. Backend: `cd backend`, `uv sync`, copy `.env.example` to `.env`, and set `JWT_SECRET` (`uv run python -c "import secrets; print(secrets.token_urlsafe(48))"`). Then `uv run pytest` and `uv run fastapi dev app/main.py --host 127.0.0.1 --port 8000`.
3. App: `cd app`, `flutter pub get`, `flutter test`, then `flutter run` with the phone connected.
