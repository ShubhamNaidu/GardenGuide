# 02 · Data model, REST CRUD and app state

Phase 2 has no AI in it on purpose. An AI agent is only as useful as the data and actions it can reach, so first we build them: your plants, their care history, to-dos and a catalog. In Phase 4 the Garden Buddy gets "tools", and those tools will call the very same functions this phase adds.

## The data model
```
User ──< Plant ──< CareTask     (to-dos: "Repot", due Saturday)
           │  └──< CareEvent    (history: "Watered", "Repotted", a note)
           └──> CatalogPlant    (optional: which kind it is, shared by everyone)
```
All tables are in [models.py](../../backend/app/models.py). `──<` means "one to many": a user has many plants, and a plant has many tasks.

- **CatalogPlant** is reference data, the same for everyone: 50 beginner plants in [seed/catalog.json](../../backend/seed/catalog.json).
- **Plant** belongs to one user. It can point to a catalog entry, which gives it a care guide and a default watering interval.
- **CareTask** is a one-off to-do. **CareEvent** is something that already happened. Keeping the history lets the AI spot trends later ("you water every 2 days, which is too often for a snake plant").

## REST: resources plus HTTP verbs
| Verb + URL | Meaning |
|---|---|
| `GET /catalog?pet_safe=true&light=low` | search the catalog (filters are query parameters) |
| `GET /catalog/5` | one catalog entry |
| `GET /plants` · `POST /plants` | list my plants · add one |
| `GET /plants/12` · `PATCH /plants/12` · `DELETE /plants/12` | read · change some fields · delete |
| `GET /plants/12/events` · `POST /plants/12/events` | history · log care |
| `GET /tasks?status=open` · `POST /tasks` · `PATCH /tasks/3` · `DELETE /tasks/3` | to-dos |

That's CRUD: **C**reate (POST), **R**ead (GET), **U**pdate (PATCH), **D**elete (DELETE). The routes are in [routers/](../../backend/app/routers/).

A few details worth noticing:
- **PATCH only changes what you send.** `body.model_dump(exclude_unset=True)` tells "not sent" apart from "sent as null". Null clears optional fields like `species`, and is ignored for required ones like `nickname`.
- **Ownership.** Every query filters by the logged-in user. Asking for someone else's plant returns **404, not 403**, so nobody can probe which ids exist ([`get_owned_plant`](../../backend/app/routers/plants.py)).
- **Derived data isn't stored.** `next_water_at` is worked out on every request from `last_watered_at` + `water_every_days` ([care.py](../../backend/app/care.py)). If we stored it, it could go stale the moment someone changes the interval.
- **Rules live in plain functions.** Ticking off a "repot" task also logs "repotted" in the history, and watering moves the watering clock. That logic is in `care.py`, not in the routes, so the agent tools in Phase 4 can reuse it.

## Seeding the catalog
At startup, [seed.py](../../backend/app/seed.py) reads `catalog.json`, validates every entry with a Pydantic model (a typo fails loudly), and **upserts by `slug`**: new entries are inserted, edited ones are updated in place, so their numeric ids never change and users' plants keep pointing at the right row.

## Time zones, a classic bug
SQLite has no time zones. It gives back `2026-12-02 10:00:00` with no zone, FastAPI sends it without a `Z`, and the phone reads it as *local* time. In India that shifts everything by 5½ hours. `UTCDateTime` in `models.py` stores UTC and always hands back a UTC-aware datetime, so the JSON ends in `Z`. The app sends `toUtc()` and only converts to local time to show "today" or "in 3 days" ([time_format.dart](../../app/lib/core/time_format.dart)).

## The app side: four layers per feature
```
features/plants/
  domain/        Plant, CareTask, CareEvent: plain classes + fromJson
  data/          PlantsRepository, TasksRepository: the only code that does HTTP
  application/   Riverpod controllers: hold the state screens show
  presentation/  screens and widgets
```
- **Riverpod state.** `plantsProvider` is an `AsyncNotifier<List<Plant>>`. Screens `watch` it and rebuild when it changes. After an add or edit we put the server's answer straight into the list, so the screen updates instantly without reloading everything ([garden_providers.dart](../../app/lib/features/plants/application/garden_providers.dart)).
- **Derived providers.** `catalogResultsProvider` *watches* the filter chips. Tap "Pet-safe" and it fetches again by itself ([catalog_providers.dart](../../app/lib/features/catalog/application/catalog_providers.dart)). The search box waits 350 ms after you stop typing (debounce) before asking the server.
- **Per-user state.** The plant and task providers watch the logged-in user's id, so after a logout and a login as someone else they start fresh.
- **`.family` and `.autoDispose`.** `plantEventsProvider(12)` is "the history of plant 12". `autoDispose` drops it when you leave the page, so it's fresh next time.

## Navigation lesson: which navigator?
The tabs live in a `StatefulShellRoute`, and each tab has its own navigator. Anything opened from inside a tab, including a bottom sheet, lands *inside that tab*, under the tab bar and the camera button. That's why the add/edit form uses `parentNavigatorKey: _rootNavigatorKey` and the sheets use `useRootNavigator: true`: they cover the whole screen ([router.dart](../../app/lib/app/router.dart), [garden_sheets.dart](../../app/lib/features/plants/presentation/garden_sheets.dart)). A widget test caught this: the sheet's "Add task" button was hidden behind the camera button.

## Tests
- Backend: [test_catalog.py](../../backend/tests/test_catalog.py), [test_plants.py](../../backend/tests/test_plants.py), [test_tasks.py](../../backend/tests/test_tasks.py) cover filters, the seed upsert, ownership (404s), the watering clock, task → history, and account deletion removing the whole garden.
- App: [fakes.dart](../../app/test/fakes.dart) replaces the repositories with in-memory versions, so [garden_test.dart](../../app/test/garden_test.dart) can click through real screens without a server.

## Try it
1. In Swagger (http://127.0.0.1:8000/docs) try `GET /catalog?category=herb&pet_safe=true`, no login needed.
2. Log in, `POST /plants` with `{"nickname": "Monty", "catalog_id": 6}`, and look at `species`, `water_every_days` and `next_water_at` in the answer.
3. `POST /plants/{id}/events` with `{"kind": "watered"}`, then `GET /plants/{id}` again: `next_water_at` moved.
4. In the app: Catalog → a plant → **Add to my garden** → **I watered it**, and watch Home move it from "Today" to "Coming up this week".
