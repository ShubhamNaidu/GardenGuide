# 04 · An AI agent: tools, a loop, and streaming

A normal AI call answers once. An **agent** can look things up first, then answer.

## The loop ([loop.py](../../backend/app/ai/agent/loop.py))
1. Send the conversation plus a list of tools.
2. If the AI asks for a tool, our code runs it and sends back the result. Repeat.
3. If it answers with text, stop. It also stops after 6 rounds, so it can't run forever.

The AI never runs code. It only says "please call `list_my_plants`".

## Tools ([tools.py](../../backend/app/ai/agent/tools.py))
A tool is a Python function, a description, and a list of inputs. Errors go back to the AI so it can correct itself.

**Safety:** the AI never chooses the user id; we use the logged-in user. Tools that change things only make a *proposal*. Nothing changes until you tap Confirm.

## Streaming ([chat.py](../../backend/app/routers/chat.py))
Server-sent events keep one response open and send small pieces: `text`, `tool`, `action`, `error`, `done`. The app reads them in [chat_repository.dart](../../app/lib/features/chat/data/chat_repository.dart).

## Memory
The AI remembers nothing. We save messages and resend the last 20 each time. We resend text only: old tool results and photos are left out to save tokens, so it looks things up again.

## Not built here
Prompt caching from the plan: that design was for Claude, and the chat now runs on Gemini.

## Try it
- "How are my plants?" and watch the chips.
- "Remind me to repot it tomorrow", tap Confirm, then open Home.
