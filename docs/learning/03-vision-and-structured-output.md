# 03 · Vision, structured output, and what an LLM call costs

> **Now running on Gemini.** Set `GEMINI_API_KEY` (free key from https://aistudio.google.com/). `AI_PROVIDER=gemini` or `claude` picks the AI ([provider.py](../../backend/app/ai/provider.py)). The ideas below are the same; the code examples show the Claude version ([client.py](../../backend/app/ai/client.py)), and [gemini.py](../../backend/app/ai/gemini.py) is the Gemini version.

Phase 3 makes the first real AI call. You photograph a plant, and Claude says what it is, how healthy it looks and what to do next. The answer is shown as cards, not a chat message. The catalog also gets a "Recommend for me" quiz, a second, smaller call.

## The whole trip of one photo
```
App                                   Backend                                  Claude API
pick photo (image_picker)  ── shrink to ≤1568 px ──►
POST /analysis (multipart) ─────────────────────► normalize (HEIC→JPEG, EXIF rotate, ≤1568 px)
                                                  gather context (profile, care history, last check)
                                                  messages.parse(image + text, schema) ─────────► thinks, fills the schema
                                                  ◄──────────────────────── PlantAnalysisResult + token usage
                                                  store photo + answer (PlantAnalysis table)
result cards  ◄──────────────────────── JSON
"Add to My Plants" ── POST /analysis/{id}/save ─► plant + chosen actions become CareTasks
```

## 1. Multimodal input: an image is just another content block
A message's `content` can be a list of blocks. We send an `image` block (base64 JPEG), then a `text` block with the context ([vision.py](../../backend/app/ai/vision.py)):
```python
{"role": "user", "content": [
    {"type": "image", "source": {"type": "base64", "media_type": "image/jpeg", "data": ...}},
    {"type": "text", "text": "Today's date: ...\nThis is their plant \"Monty\" ..."},
]}
```
**Images cost tokens.** The more pixels, the more input tokens. Above roughly 1568 px on the long edge, the model scales the image down anyway, so we shrink it first: once on the phone (smaller upload) and again on the server, which is the one we trust ([images.py](../../backend/app/images.py)). The server also:
- converts **HEIC** (the iPhone's default format) to JPEG, using `pillow-heif`;
- applies the **EXIF rotation**. Phones often save pictures sideways, with a tag that says "rotate me". Claude doesn't read that tag, so we rotate the pixels themselves.

## 2. Structured output: no parsing free text
Instead of asking for prose and hoping it has the right shape, we give the API a schema. The answer is guaranteed to match it.
```python
response = client.beta.messages.parse(..., output_format=PlantAnalysisResult)
result = response.parsed_output        # a validated PlantAnalysisResult object
```
The schema is a Pydantic class ([ai/schemas.py](../../backend/app/ai/schemas.py)). A few lessons from writing it:
- **Field descriptions are prompts.** "0 (dying) to 100 (perfect), judged only from what is visible" tells Claude how to fill `score`.
- **Ranges go in the description, not as validators.** The API doesn't enforce min/max, and a strict validator would turn "score 101" into a crash. We clamp numbers in code instead (`clamp_numbers`).
- **Every field is required.** "Nothing" is `null` or `[]`, so the app always gets the same shape. The Flutter side is plain `fromJson` code ([analysis.dart](../../app/lib/features/analysis/domain/analysis.dart)).
- **Reuse your own enums.** Actions use the same `TaskCategory` as care tasks, so saving one as a task is a direct copy.

## 3. The prompt and the context
- The **system prompt** ([plant_analysis.md](../../backend/app/ai/prompts/plant_analysis.md)) sets the role, the audience (beginners) and the judgement rules: be honest about confidence, only claim what's visible, ask for a retake when the photo is bad.
- The **context** is the part that makes the advice personal, built in `_gather_context` ([analysis.py](../../backend/app/routers/analysis.py)): where you live, whether you have pets, when you last watered, recent care, and the previous photo check (so Claude can fill `trend_note`: "better than 5 days ago").
- **Why can it "know" a plant?** The model learned visual patterns from huge amounts of images with text: leaf shapes, variegation, the yellowing of overwatering, spider-mite webbing. It can't see roots or soil moisture, and its confidence isn't perfectly calibrated. That's why the schema asks for alternatives and evidence, and why Phase 6 adds a specialist species API and Phase 9 measures accuracy.

## 4. Thinking, effort, and cost
- `claude-opus-5-5` always thinks before answering. You don't turn thinking on or off; you set **effort** (`output_config={"effort": "medium"}`). More effort means better reasoning, more output tokens (thinking counts as output), more time and more money. Analysis uses `medium` and the quiz uses `low`, set in [config.py](../../backend/app/config.py).
- Every response reports `usage.input_tokens` and `usage.output_tokens`. We store them per analysis and show them under the result: *"1800 input + 700 output tokens · about $0.02"*. At $4 / $20 per million tokens, a photo check costs a couple of US cents.
- **Prompt caching**: the quiz's system prompt contains the whole catalog, the same text every time. It's marked with `cache_control`, so repeated calls can read it from cache at a tenth of the price. If the cached part is below the model's minimum size, the API simply doesn't cache. You can check `usage.cache_read_input_tokens`.

## 5. When things go wrong
- **Always check `stop_reason` before reading the answer** ([client.py](../../backend/app/ai/client.py)). `refusal` means the model declined; `max_tokens` means it was cut off. In both cases the output may not match the schema.
- **Server-side fallback** (`fallbacks="default"` with the `server-side-fallback-2026-07-01` beta): if the model declines for policy reasons, the API retries on a fallback model inside the same call. `response.model` tells you which model actually answered.
- **API errors become friendly HTTP errors**, most specific first: a bad key → 503 "check the key", rate limit → 429 "try again in a minute", timeout → 504, no network → 502. The SDK already retries 429s and 5xx errors twice.
- No key in `backend/.env` → 503 "The AI isn't set up yet", instead of a crash.

## 6. Keeping the API key safe, and keeping tests free
- The key lives only in `backend/.env` and is read by the server ([config.py](../../backend/app/config.py)). The app never sees it.
- Routes get the client through a FastAPI dependency (`ClaudeDep`), so tests swap in a **fake client** ([fake_claude.py](../../backend/tests/fake_claude.py)). The fake records what we *sent* (model, effort, image size, context text) and returns a canned answer. 15 tests run in a second, cost nothing, and never touch the network. A test fixture also removes any real key during tests, so a forgotten fake gives a 503, never a paid call.

## 7. Phone details (both platforms)
- **image_picker** opens the system camera and photo picker. The photo pickers need no library permission. The camera asks once, using the `NSCameraUsageDescription` text in Info.plist on iOS.
- After a "no", the system won't ask again. The app catches `camera_access_denied` and offers **Open Settings** (the `app_settings` package) ([camera_screen.dart](../../app/lib/features/camera/camera_screen.dart)).
- Uploads use `multipart/form-data`, and the AI call can take up to a minute, so that one request gets a 3-minute timeout ([analysis_repository.dart](../../app/lib/features/analysis/data/analysis_repository.dart)).
- A small fix in the token refresh: an upload's `FormData` can only be sent once, so a retry after refreshing the login sends a clone ([api_client.dart](../../app/lib/core/network/api_client.dart)).
- Photos are served by the backend behind your login (`GET /plants/{id}/photo`). The app loads them through Dio, which sends the token, and shows them with `Image.memory`.

## Try it
1. Put your key in `backend/.env` (`GEMINI_API_KEY=...`) and restart the backend.
2. In Swagger (`/docs`), log in, then `POST /analysis` with a photo. Look at `result`, `input_tokens`, `output_tokens` and `estimated_cost_usd`.
3. Photograph a plant you've already added, with a note like "leaves going yellow". Save it, then check again in a few days and read the `trend_note`.
4. Change `ANALYSIS_EFFORT=low` in `.env`, restart, analyze the same photo, and compare the tokens, the time and the answer.
5. Photograph your coffee mug. The answer should say it's not a plant and offer a retake.
