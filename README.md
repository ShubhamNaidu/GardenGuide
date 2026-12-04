<p align="center">
  <img src="docs/images/app-icon.png" width="128" height="128" alt="Garden Guide app icon">
</p>

<h1 align="center">Garden Guide</h1>

<p align="center">
  <strong>Grow happy plants, one photo at a time.</strong><br>
  A plant-care app for beginners, with an AI that can look at your plants.
</p>

<p align="center">
  <img alt="Android and iOS" src="https://img.shields.io/badge/platform-Android%20%7C%20iOS-2E7D32">
  <img alt="Flutter 3.50" src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white">
  <img alt="FastAPI server in Python 3.12" src="https://img.shields.io/badge/server-FastAPI%20%2B%20Python%203.12-009688?logo=fastapi&logoColor=white">
  <img alt="AI by Google Gemini" src="https://img.shields.io/badge/AI-Google%20Gemini-4285F4?logo=googlegemini&logoColor=white">
  <img alt="Learning project, phases 0 to 4 done" src="https://img.shields.io/badge/learning%20project-phases%200%E2%80%934%20done-8BC34A">
</p>

<p align="center">
  <img src="docs/images/store-1-today.png" width="19%" alt="Today's plant jobs, at a glance">
  <img src="docs/images/store-2-photo-check.png" width="19%" alt="Snap a photo. Get a diagnosis.">
  <img src="docs/images/store-3-garden-buddy.png" width="19%" alt="Ask Garden Buddy about your plants">
  <img src="docs/images/store-4-recommend.png" width="19%" alt="Find plants that suit your home">
  <img src="docs/images/store-5-plant-page.png" width="19%" alt="A page for every plant">
</p>

<p align="center">
  <a href="#see-it-in-action">See it in action</a> ·
  <a href="#features">Features</a> ·
  <a href="#how-the-ai-works">How the AI works</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#run-it">Run it</a> ·
  <a href="#how-its-built">How it's built</a>
</p>

## What is Garden Guide?

Garden Guide helps beginners keep their plants alive.

It keeps track of when each plant needs water and what else needs doing, and shows it all on one screen. Not sure what's wrong with a plant? Take a photo, and the AI tells you what the plant is, how healthy it looks and what to do next. You can also ask **Garden Buddy**, a chat assistant that knows your garden.

This repository has the full source code: a Flutter app for Android and iPhone, and a Python server that stores your garden and talks to the AI. It's a learning project, so each phase adds one AI idea. The notes are in [docs/learning](docs/learning/).

**Highlights**

- 📋 **Today's jobs.** Watering and tasks for all your plants on one screen.
- 📸 **Photo check.** Learn what a plant is, how healthy it looks and what to do next.
- 💬 **Garden Buddy.** Ask about your plants in plain words. It can set reminders for you, but only after you say yes.
- 🪴 **A page for every plant.** Watering schedule, to-do list, care history and a care guide.
- 🌿 **50-plant catalog.** Search it, or filter by pet-safe, low light, beginner-friendly and more.
- ✨ **Recommend for me.** Answer four questions, and the AI picks plants that suit your home.
- 🌗 **Light and dark mode.**

<p align="center"><sub>Screenshots and recordings use a demo account with made-up plants. The AI answers in them are real.</sub></p>

## See it in action

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/images/demo-photo-check.gif" width="220" alt="Checking a plant from a photo and saving it as a new plant"></td>
    <td align="center" width="33%"><img src="docs/images/demo-garden-buddy.gif" width="220" alt="Asking Garden Buddy how the plants are doing, then confirming a reminder"></td>
    <td align="center" width="33%"><img src="docs/images/demo-home.gif" width="220" alt="Watering a plant from Home, then opening a plant's page"></td>
  </tr>
  <tr>
    <td align="center"><b>Check a plant with a photo</b><br><sub>Pick a photo, add a note, read the diagnosis, then save it as a new plant.</sub></td>
    <td align="center"><b>Ask Garden Buddy</b><br><sub>Ask how your plants are doing, then let it add a reminder you confirm.</sub></td>
    <td align="center"><b>Your garden at a glance</b><br><sub>Water a plant with one tap, then open a plant's page and history.</sub></td>
  </tr>
</table>

<sub>The clips play faster than real time, and the waits for the AI are cut short. In real use, an answer takes about 10 to 30 seconds.</sub>

## Features

### 📋 Your plants' jobs, at a glance

Home shows what needs doing, sorted by when it's due.

- **Today:** plants to water and tasks that are due. Late ones say so, for example "1 day late".
- **Coming up this week**, then **Anytime** for tasks with no date.
- Tap the drop to mark a plant as watered. Garden Guide works out when it needs water next.
- Tick a task to finish it. It's added to that plant's history.

### 🪴 A page for every plant

- The plant's photo, type, where it lives, its stage (for example Flowering or Fruiting) and its health score from the last photo check.
- **Watering:** when it's due, how often, and an **I watered it** button.
- **To do:** your own tasks and the ones the AI suggested. Tap **Add task** to add one.
- **History:** everything you logged: watering, feeding, pruning, repotting, pest treatments and notes.
- **Care guide:** light, water, humidity, temperature, tips and common problems for that kind of plant.

<p align="center">
  <img src="docs/images/screen-my-plants.png" width="23%" alt="My Plants list with six plants and when each needs water">
  <img src="docs/images/screen-plant-page.png" width="23%" alt="Monty the monstera: health 95, watering card and to-do list">
  <img src="docs/images/screen-care-guide.png" width="23%" alt="Photo checks, care guide and notes for Monty">
  <img src="docs/images/screen-log-care.png" width="23%" alt="Log care sheet with Pruned selected">
</p>

### 📸 Photo check

1. Tap the camera button. Take a photo, or pick one from your library.
2. Say which plant it is (or "a new plant"). Add a note if something worries you.
3. Read the answer:
   - what the plant is, and how sure the AI is,
   - a health score out of 100,
   - a warning if it isn't safe for pets or children,
   - what the AI noticed, with how likely and how serious each problem is,
   - next steps you can add as tasks, and care basics.
4. Save it as a new plant, or into the history of a plant you already have.

If the photo is too dark or blurry, it asks for a clearer one. If a problem looks serious or unclear, it suggests asking a local nursery or plant expert.

Each answer also shows which AI model replied and roughly what it cost. The AI can be wrong, so the app reminds you to check the soil and leaves yourself too.

<p align="center">
  <img src="docs/images/screen-photo-picked.png" width="23%" alt="A pothos leaf with yellow spots, ready to check">
  <img src="docs/images/screen-diagnosis.png" width="23%" alt="Golden pothos, 85% sure, health 60 out of 100, with a pet warning">
  <img src="docs/images/screen-diagnosis-details.png" width="23%" alt="Leaf spot and damage the AI noticed, and next steps to add as tasks">
  <img src="docs/images/screen-new-plant.png" width="23%" alt="The new plant Goldie with the AI's tasks">
</p>

### 💬 Garden Buddy

- Ask about your plants in plain words, for example "How are my plants doing?"
- Before it answers, it can look up your plants, their history, your tasks and the catalog. A small label shows what it's doing, like "Checking your plants…".
- It knows whether you have pets and how much gardening experience you have.
- It can offer to **add a reminder** or **log care** for you. Nothing changes until you tap **Confirm**.
- You can attach a photo to a question.

<p align="center">
  <img src="docs/images/screen-chat-start.png" width="30%" alt="Garden Buddy's start screen with two suggested questions">
  <img src="docs/images/screen-chat-reminder.png" width="30%" alt="Garden Buddy answers, then offers a reminder with a Confirm button">
  <img src="docs/images/screen-home-reminder.png" width="30%" alt="Home now lists Feed Monty, due tomorrow">
</p>

### 🌿 Catalog and "Recommend for me"

- **50 plants:** houseplants, succulents, herbs, vegetables, fruit and flowers.
- Search by name. Filter by type (houseplants, herbs, vegetables…) or by **Beginner-friendly**, **Pet-safe**, **Low light**, **Indoors**, **Outdoors**, **Edible**, **Air-purifying** or **Small space**.
- Every plant has a care guide. Tap **Add to my garden** to add it in one step.
- **Recommend for me:** say where the plant will live, how much light there is, how much time you have and what you'd like. The AI picks 3 to 5 plants from the catalog and says why each one fits. Turn on **I have pets**, and it only suggests pet-safe plants.

<p align="center">
  <img src="docs/images/screen-catalog.png" width="23%" alt="Catalog filtered to 26 pet-safe plants">
  <img src="docs/images/screen-plant-guide.png" width="23%" alt="Spider plant care guide">
  <img src="docs/images/screen-recommend-quiz.png" width="23%" alt="Recommend for me questions with answers picked">
  <img src="docs/images/screen-recommendations.png" width="23%" alt="Three plants the AI picked, with a reason for each">
</p>

### 🌗 Light and dark mode

The app follows your phone's setting.

<p align="center">
  <img src="docs/images/screen-dark-home.png" width="30%" alt="Home in dark mode">
  <img src="docs/images/screen-dark-plant.png" width="30%" alt="A plant's page in dark mode">
  <img src="docs/images/screen-dark-chat.png" width="30%" alt="Garden Buddy in dark mode">
</p>

## How the AI works

The app never talks to the AI directly. It talks to the Garden Guide server, and only the server holds the AI key.

```mermaid
flowchart LR
    App["📱 Garden Guide app<br>Android and iOS"] -- "sign-in token" --> Server["🐍 Garden Guide server<br>FastAPI"]
    Server --> DB[("SQLite database<br>and photo folder")]
    Server -- "photo + note<br>quiz answers<br>chat messages" --> AI["✨ Google Gemini"]
```

| Feature | What the server does |
|---|---|
| **Photo check** | Cleans up the photo, then sends it with your note to Gemini. Gemini must answer in a fixed format ("structured output"): the plant, how sure it is, health, problems and next steps. The server then looks for the plant in the catalog, so saving it can add a care guide. |
| **Recommend for me** | Sends your answers and the catalog. Gemini may only pick plants from the catalog, again in a fixed format. |
| **Garden Buddy** | Runs an *agent loop* written by hand, with no framework. Gemini can call **tools** to read your garden, then answer. It can take up to 6 steps per message. Progress is streamed to the app as it happens. |

Garden Buddy's tools:

| Tool | What it does |
|---|---|
| `list_my_plants` | Your plants, with their health and watering. |
| `get_plant_details` | One plant's care history, notes and care guide. |
| `list_tasks` | Your open tasks. |
| `search_catalog` | Finds plants in the catalog by name. |
| `propose_reminder` | **Offers** to add a reminder. You see a Confirm button. |
| `propose_care_log` | **Offers** to log care, such as watering. You see a Confirm button. |

The two `propose_` tools can't change anything by themselves. The change only happens when you tap **Confirm**.

**When Google is busy:** if the main model (Gemini 3.8 Flash) is overloaded, the server tries a backup (Gemini 3.5 Flash-Lite). If both are busy, the app says so and asks you to try again in a few minutes. The AI answers in this README's screenshots and clips came from the backup model.

**Claude instead of Gemini:** set `AI_PROVIDER=claude` in `backend/.env` to use Anthropic's Claude for photo checks and the quiz. Garden Buddy always uses Gemini.

## Privacy

> **🔒 Your garden lives on your own server.**
>
> The app only talks to the Garden Guide server you run. There are no ads and no analytics.

- The server keeps your account, plants, tasks, history, photos and chats in a SQLite database and a photo folder.
- Passwords are scrambled with Argon2 before they're saved, so they're never stored as plain text. The app keeps its sign-in token in the phone's secure storage.
- **The AI features send some data to Google:** the photo and your note (photo check), your quiz answers (Recommend for me), and your chat messages plus the garden details Garden Buddy looks up. If you switch to Claude, photo checks and the quiz go to Anthropic instead.
- Photos are re-saved before they're stored or sent to the AI. This removes hidden details, such as where the photo was taken.
- **Delete account** (in your profile) removes your plants, tasks, history, photos and chats from the server.

## Information

<table>
  <tr><td><b>Made for</b></td><td>Android 7.0 or later, and iPhone with iOS 15 or later</td></tr>
  <tr><td><b>Account</b></td><td>Email and password, stored on your own server</td></tr>
  <tr><td><b>Internet</b></td><td>Needed, to reach your server. The AI features also need the server to reach Google.</td></tr>
  <tr><td><b>AI</b></td><td>Google Gemini (photo check, Recommend for me, Garden Buddy). Claude is optional for the first two.</td></tr>
  <tr><td><b>Data collected</b></td><td>None by the app's makers. See <a href="#privacy">Privacy</a> for what goes to the AI.</td></tr>
  <tr><td><b>Language</b></td><td>English</td></tr>
  <tr><td><b>Status</b></td><td>Learning project. Phases 0 to 4 are done.</td></tr>
</table>

## For developers

### Run it

You need a Mac with Flutter, Xcode (for iOS) or Android Studio (for Android), and [uv](https://docs.astral.sh/uv/) for Python. The AI features need a Gemini API key.

**1. Backend** (first time: `cp backend/.env.example backend/.env`, then set `JWT_SECRET` and, for the AI features, `GEMINI_API_KEY`)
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

### How it's built

| Part | Built with |
|---|---|
| App | Flutter 3.50 (Dart 3.14), Material 3, light and dark themes |
| State | Riverpod 3 |
| Navigation | go_router 18, with 4 tabs and a camera button |
| Networking | Dio. The sign-in token is kept in `flutter_secure_storage` |
| Photos | `image_picker` (camera or library) |
| Server | FastAPI, SQLModel and SQLite, run with uv |
| Sign-in | Argon2 password hashes and JWT tokens |
| AI | Google Gemini with a backup model; Claude optional for photo checks and the quiz |
| Tests | pytest for the server, `flutter test` for the app |

```text
app/                Flutter app (Android + iOS)
├── lib/app/        Theme, router and the tab shell
├── lib/core/       API client, secure token storage, shared widgets
└── lib/features/   auth, home, plants, catalog, camera, analysis, chat, profile
backend/            FastAPI server
├── app/routers/    REST endpoints: plants, tasks, catalog, analysis, recommend, chat, me
├── app/ai/         Gemini and Claude clients, prompts, Garden Buddy's loop and tools
└── seed/           The 50-plant catalog
docs/learning/      Notes explaining each concept, phase by phase
```

### Data model

```mermaid
erDiagram
    User ||--o{ Plant : owns
    CatalogPlant |o--o{ Plant : "care guide for"
    Plant ||--o{ CareTask : "to do"
    Plant ||--o{ CareEvent : history
    Plant |o--o{ PlantAnalysis : "photo checks"
    User ||--o{ ChatSession : chats
    ChatSession ||--o{ ChatMessage : contains
    ChatSession ||--o{ ChatAction : offers

    User {
        string email
        string name
        bool has_pets
        string experience_level
    }
    Plant {
        string nickname
        string species
        string placement
        int health_score
        int water_every_days
        datetime last_watered_at
    }
    CareTask {
        string title
        string category
        datetime due_at
        datetime done_at
        string source
    }
    CareEvent {
        string kind
        string note
        datetime happened_at
    }
    PlantAnalysis {
        string image_path
        json result_json
        string model
        int input_tokens
        int output_tokens
    }
    ChatMessage {
        string role
        string text
        bool had_photo
    }
    ChatAction {
        string kind
        string label
        string status
    }
```

### Learning notes

Each phase has a note that explains the idea behind it:

1. [Architecture and sign-in](docs/learning/01-architecture-and-auth.md)
2. [Data model and REST CRUD](docs/learning/02-data-model-and-rest-crud.md)
3. [Vision and structured output](docs/learning/03-vision-and-structured-output.md)
4. [The agent loop and tools](docs/learning/04-agent-loop-and-tools.md)

## Phases

- [x] 0 Machine setup
- [x] 1 Skeleton + login (JWT), 5-tab shell
- [x] 2 My Plants + Catalog (no AI yet): CRUD, catalog filters, tasks, care history
- [x] 3 Camera + Claude vision analysis (structured output), "Recommend for me" quiz
- [x] 4 Garden Buddy chat: hand-written agent loop, tools, streaming

The project stops here for now. These ideas are out of scope and may be picked up later:
- 5 MCP server + backend as MCP client
- 6 RAG + specialist APIs (Pl@ntNet, weather)
- 7 Multi-agent + guardrails
- 8 Own leaf-disease model (transfer learning → ONNX)
- 9 Evals + observability
- 10 Deploy + Play Store / TestFlight

## Photo credits

The plant photos in the screenshots are in the public domain ([CC0](https://creativecommons.org/publicdomain/zero/1.0/)), found through [Openverse](https://openverse.org/). Thank you to the photographers:

| Photo | Photographer | Source |
|---|---|---|
| Monty (monstera) | Botswanabugs | [iNaturalist](https://www.inaturalist.org/photos/69537952) |
| Fernie (Boston fern) | 哔肖哔嘤 | [Flickr](https://www.flickr.com/photos/134984806@N05/52599262706) |
| Lily (peace lily) | Swetha B Chandran | [WordPress Photo Directory](https://wordpress.org/photos/photo/286ad5e806/) |
| Sid (snake plant) | Bigul Malayi | [WordPress Photo Directory](https://wordpress.org/photos/photo/358687d150/) |
| Balcony tomatoes | María Cortés | [WordPress Photo Directory](https://wordpress.org/photos/photo/86665777c8/) |
| Kitchen basil | Md Mazedul Islam | [WordPress Photo Directory](https://wordpress.org/photos/photo/4976470fc8/) |
| Pothos with leaf spot (photo check) | Plant pests and diseases | [Flickr](https://www.flickr.com/photos/62295966@N07/43235198214) |
