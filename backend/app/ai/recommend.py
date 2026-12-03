"""The catalog's "Recommend for me" quiz: a small text-only Claude call.

Claude may only choose from our own catalog. We list the catalog in the system prompt and then
check every slug it returns, so it can never recommend a plant the app doesn't know.
"""

from pathlib import Path

import anthropic

from app.ai.client import FALLBACK_BETA, Usage, read_parsed
from app.ai.schemas import Recommendations
from app.config import get_settings
from app.models import CatalogPlant

PROMPT = (Path(__file__).parent / "prompts" / "recommend.md").read_text(encoding="utf-8")


def catalog_lines(plants: list[CatalogPlant]) -> str:
    """One compact line per plant: enough to choose, without the long tips."""
    rows = []
    for p in plants:
        where = "indoor+outdoor" if p.indoor and p.outdoor else ("indoor" if p.indoor else "outdoor")
        rows.append(
            f"{p.slug} | {p.common_name} | {p.category} | {p.difficulty} | {p.light} | "
            f"{p.water_every_days} | {'pet-safe' if p.pet_safe else 'not pet-safe'} | {where} | "
            f"{p.size} | {'edible' if p.edible else '-'}"
        )
    return "\n".join(rows)


def recommend_plants(
    client: anthropic.Anthropic, catalog: list[CatalogPlant], answers: str
) -> tuple[Recommendations, Usage]:
    settings = get_settings()
    response = client.beta.messages.parse(
        model=settings.claude_model,
        max_tokens=4000,
        # The prompt + catalog is the same for every request, so it's marked for prompt
        # caching: repeat requests can read it from the cache at a tenth of the price.
        # (Below the model's minimum cacheable size, the API silently doesn't cache.)
        system=[
            {
                "type": "text",
                "text": PROMPT + catalog_lines(catalog),
                "cache_control": {"type": "ephemeral"},
            }
        ],
        messages=[{"role": "user", "content": answers}],
        output_format=Recommendations,
        output_config={"effort": settings.recommend_effort},
        betas=[FALLBACK_BETA],
        fallbacks="default",
    )
    return read_parsed(response)
