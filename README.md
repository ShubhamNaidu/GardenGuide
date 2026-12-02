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

## Run it locally

**1. Backend** (first time: `copy backend\.env.example backend\.env` and set `JWT_SECRET`)
```powershell
cd backend
uv run fastapi dev app/main.py --host 127.0.0.1 --port 8000
```
API docs: http://127.0.0.1:8000/docs - tests: `uv run pytest`

**2. App on an Android phone** (USB debugging on, phone plugged in)
```powershell
adb reverse tcp:8000 tcp:8000
cd app
flutter run
```
`adb reverse` makes `127.0.0.1:8000` on the phone reach the backend on this PC. The Android emulator and the iOS Simulator reach `127.0.0.1` directly.

**A physical iPhone** can't use adb. Pass your PC's LAN IP (and allow port 8000 through Windows Firewall), or use an HTTPS tunnel:
```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.50:8000
```
iOS builds need macOS. Use a Mac, or a cloud macOS CI (Codemagic / GitHub Actions) with TestFlight.

## Phases
- [x] 0 Machine setup
- [x] 1 Skeleton + login (JWT), 5-tab shell
- [ ] 2 My Plants + Catalog
- [ ] 3 Camera + Claude vision analysis (structured output)
- [ ] 4 Garden Buddy chat: hand-written agent loop, tools, streaming
- [ ] 5 MCP server + backend as MCP client
- [ ] 6 RAG + specialist APIs (Pl@ntNet, weather)
- [ ] 7 Multi-agent + guardrails
- [ ] 8 Own leaf-disease model (transfer learning → ONNX)
- [ ] 9 Evals + observability
- [ ] 10 Deploy + Play Store / TestFlight
