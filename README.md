# Garden Guide

A gardening guide for beginners (Android + iOS, built with Flutter) with a Python backend that runs the AI:
plant photo analysis, a chatbot agent ("Garden Buddy"), an MCP server, RAG, and our own ML model.
It's a learning project, so every phase adds one AI concept. See [docs/learning/](docs/learning/).

```
app/          Flutter app (Android + iOS)
backend/      FastAPI server: auth, plants, AI (the API key lives only here)
docs/learning Notes explaining each concept, phase by phase
```
Coming in later phases: `mcp_server/`, `knowledge/`, `ml/`, `evals/`.

## Run it locally (macOS)

**1. Backend** (first time: `cp backend/.env.example backend/.env`, then set `JWT_SECRET` and, for the AI features, `ANTHROPIC_API_KEY`)
```bash
cd backend
uv run fastapi dev app/main.py --host 127.0.0.1 --port 8000
```
API docs: http://127.0.0.1:8000/docs - tests: `uv run pytest`. The plant catalog loads from `backend/seed/catalog.json` at startup.

**2. App on the iOS Simulator or Android emulator**
```bash
cd app
flutter run
```
Both reach the backend at `127.0.0.1:8000` directly.

**Android phone** (USB debugging on): run `adb reverse tcp:8000 tcp:8000` first, so the phone's `127.0.0.1:8000` reaches this Mac.

**A physical iPhone** can't use adb. Pass the Mac's LAN IP, or use an HTTPS tunnel:
```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.50:8000
```
iOS builds fail with "resource fork, Finder information, or similar detritus not allowed" if the project sits in an iCloud-synced folder (Desktop or Documents with iCloud Drive on). Keep it in a folder iCloud doesn't sync, such as `~/Developer`.

## Phases
- [x] 0 Machine setup
- [x] 1 Skeleton + login (JWT), 5-tab shell
- [x] 2 My Plants + Catalog (no AI yet): CRUD, catalog filters, tasks, care history
- [x] 3 Camera + Claude vision analysis (structured output), "Recommend for me" quiz
- [ ] 4 Garden Buddy chat: hand-written agent loop, tools, streaming
- [ ] 5 MCP server + backend as MCP client
- [ ] 6 RAG + specialist APIs (Pl@ntNet, weather)
- [ ] 7 Multi-agent + guardrails
- [ ] 8 Own leaf-disease model (transfer learning → ONNX)
- [ ] 9 Evals + observability
- [ ] 10 Deploy + Play Store / TestFlight
