"""The switch: AI_PROVIDER in backend/.env decides whether Gemini or Claude answers.

Both have the same `ask` method, so the rest of the app doesn't care which one it is.
"""

from typing import Annotated

from fastapi import Depends, HTTPException

from app.ai.client import ClaudeAI, make_claude_client
from app.ai.gemini import GeminiAI, make_gemini_client
from app.config import get_settings

AI = GeminiAI | ClaudeAI


def get_ai() -> AI:
    settings = get_settings()
    gemini = settings.ai_provider == "gemini"
    key = settings.gemini_api_key if gemini else settings.anthropic_api_key
    if not key:
        name = "GEMINI_API_KEY" if gemini else "ANTHROPIC_API_KEY"
        raise HTTPException(503, f"The AI isn't set up yet: add {name} to backend/.env and restart the server.")
    return GeminiAI(make_gemini_client(key)) if gemini else ClaudeAI(make_claude_client(key))


AIDep = Annotated[AI, Depends(get_ai)]
