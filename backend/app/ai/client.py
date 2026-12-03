"""The single place the backend creates the Claude client and turns its errors into HTTP errors.

Routes get the client through the `ClaudeDep` dependency, so tests can swap in a fake one and
never call the real API (or spend money).
"""

from dataclasses import dataclass
from functools import lru_cache
from typing import Annotated, Any

import anthropic
from fastapi import Depends, HTTPException, status

from app.config import get_settings

# Opt-in server-side fallback: if the model declines a request for policy reasons, the API
# retries it on a default fallback model inside the same call, instead of just stopping.
FALLBACK_BETA = "server-side-fallback-2026-07-01"


@lru_cache
def _make_client(api_key: str) -> anthropic.Anthropic:
    # Analysis can take a while (the model looks closely and thinks), so allow up to 2 minutes.
    # The SDK already retries rate limits, 5xx errors and dropped connections twice.
    return anthropic.Anthropic(api_key=api_key, timeout=120.0, max_retries=2)


def get_claude() -> anthropic.Anthropic:
    api_key = get_settings().anthropic_api_key
    if not api_key:
        raise HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE,
            "The AI isn't set up yet: add ANTHROPIC_API_KEY to backend/.env and restart the server.",
        )
    return _make_client(api_key)


ClaudeDep = Annotated[anthropic.Anthropic, Depends(get_claude)]


@dataclass
class Usage:
    """Which model answered and what it cost. Output tokens include the model's thinking."""

    model: str
    input_tokens: int
    output_tokens: int
    cache_read_tokens: int = 0

    @property
    def estimated_cost_usd(self) -> float:
        settings = get_settings()
        cost = (
            self.input_tokens * settings.claude_input_usd_per_mtok
            + self.output_tokens * settings.claude_output_usd_per_mtok
        ) / 1_000_000
        return round(cost, 4)


def read_parsed(response: Any) -> tuple[Any, Usage]:
    """Check why the model stopped before trusting its answer, then return (answer, usage).

    Always look at `stop_reason` first: on a refusal or when it ran out of tokens, the output
    may be missing or not match the schema.
    """
    if response.stop_reason == "refusal":
        raise HTTPException(
            status.HTTP_422_UNPROCESSABLE_CONTENT,
            "The AI declined to analyze this. Try a different photo.",
        )
    if response.stop_reason == "max_tokens" or response.parsed_output is None:
        raise HTTPException(status.HTTP_502_BAD_GATEWAY, "The AI's answer was cut off. Please try again.")

    usage = Usage(
        model=response.model,  # can differ from the one we asked for if a fallback answered
        input_tokens=response.usage.input_tokens,
        output_tokens=response.usage.output_tokens,
        cache_read_tokens=getattr(response.usage, "cache_read_input_tokens", None) or 0,
    )
    return response.parsed_output, usage


def ai_error_to_http(error: anthropic.APIError) -> HTTPException:
    """Most specific first: each kind of failure gets a message the user can act on."""
    if isinstance(error, anthropic.AuthenticationError):
        return HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE,
            "The Anthropic API key in backend/.env was rejected. Check it and restart the server.",
        )
    if isinstance(error, anthropic.RateLimitError):
        return HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "The AI is busy. Try again in a minute.")
    if isinstance(error, anthropic.APITimeoutError):
        return HTTPException(status.HTTP_504_GATEWAY_TIMEOUT, "The AI took too long to answer. Please try again.")
    if isinstance(error, anthropic.APIConnectionError):
        return HTTPException(status.HTTP_502_BAD_GATEWAY, "Couldn't reach the AI service. Check the server's internet.")
    if isinstance(error, anthropic.BadRequestError):
        return HTTPException(status.HTTP_502_BAD_GATEWAY, f"The AI rejected the request: {error.message}")
    return HTTPException(status.HTTP_502_BAD_GATEWAY, "The AI service had a problem. Please try again.")
