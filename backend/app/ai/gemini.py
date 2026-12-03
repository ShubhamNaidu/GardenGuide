"""Asks Google Gemini. Its API has a free tier (with limits).

On the free tier Google may use what you send to improve its products.
"""

from functools import lru_cache

from fastapi import HTTPException, status
from google import genai
from google.genai import errors, types
from httpx import RequestError
from pydantic import BaseModel, ValidationError

from app.ai.client import Usage
from app.config import get_settings


@lru_cache
def make_gemini_client(api_key: str) -> genai.Client:
    return genai.Client(api_key=api_key, http_options=types.HttpOptions(timeout=60_000))  # milliseconds


class GeminiAI:
    def __init__(self, client: genai.Client) -> None:
        self.client = client

    def ask[T: BaseModel](
        self, *, system: str, text: str, schema: type[T], effort: str, max_tokens: int, jpeg: bytes | None = None
    ) -> tuple[T, Usage]:
        contents: list = [types.Part.from_bytes(data=jpeg, mime_type="image/jpeg")] if jpeg else []
        contents.append(types.Part.from_text(text=text))
        # Gemini calls effort "thinking level" and stops at high.
        level = effort if effort in ("low", "medium", "high") else "high"
        config = types.GenerateContentConfig(
            system_instruction=system,
            response_mime_type="application/json",
            response_json_schema=schema.model_json_schema(),
            max_output_tokens=max_tokens,
            thinking_config=types.ThinkingConfig(thinking_level=level.upper()),
        )
        settings = get_settings()
        generate = self.client.models.generate_content
        try:
            try:
                response = generate(model=settings.gemini_model, contents=contents, config=config)
            except errors.APIError as error:
                if error.code not in (503, 504):  # 503/504 = Google is overloaded
                    raise
                response = generate(model=settings.gemini_backup_model, contents=contents, config=config)
        except errors.APIError as error:
            raise _to_http(error) from error
        except RequestError as error:  # no network, or too slow
            raise HTTPException(status.HTTP_502_BAD_GATEWAY, "Couldn't reach the AI service. Please try again.") from error

        # Check why it stopped before trusting the answer.
        reason = response.candidates[0].finish_reason if response.candidates else None
        refusals = (
            types.FinishReason.SAFETY,
            types.FinishReason.PROHIBITED_CONTENT,
            types.FinishReason.BLOCKLIST,
            types.FinishReason.IMAGE_SAFETY,
        )
        if reason is None or reason in refusals:
            raise HTTPException(
                status.HTTP_422_UNPROCESSABLE_CONTENT, "The AI declined to answer this. Try a different photo."
            )
        try:
            if reason != types.FinishReason.STOP:
                raise ValueError(reason)
            answer = schema.model_validate_json(response.text or "")
        except (ValidationError, ValueError) as error:
            raise HTTPException(
                status.HTTP_502_BAD_GATEWAY, "The AI's answer was incomplete. Please try again."
            ) from error

        used = response.usage_metadata
        return answer, Usage(
            model=response.model_version or get_settings().gemini_model,
            input_tokens=(used and used.prompt_token_count) or 0,
            output_tokens=((used and used.candidates_token_count) or 0) + ((used and used.thoughts_token_count) or 0),
            cache_read_tokens=(used and used.cached_content_token_count) or 0,
        )


def _to_http(error: errors.APIError) -> HTTPException:
    if error.code in (401, 403) or "API key" in (error.message or ""):
        return HTTPException(503, "The Gemini API key in backend/.env was rejected. Check it and restart the server.")
    if error.code == 402:
        return HTTPException(503, "The Gemini project's prepaid credit is used up. Use a key from a project without billing.")
    if error.code in (503, 504):
        return HTTPException(503, "Google's AI is very busy right now. Please try again in a few minutes.")
    if error.code == 429:
        return HTTPException(429, "The free AI limit was reached. Wait a minute, or try again tomorrow.")
    return HTTPException(502, "The AI service had a problem. Please try again.")
