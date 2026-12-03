"""The catalog's "Recommend for me" quiz: a small text-only Claude call.

Claude may only choose from our own catalog. We list the catalog in the system prompt and then
check every slug it returns, so it can never recommend a plant the app doesn't know.
"""

from pathlib import Path

from app.ai.client import Usage
from app.ai.provider import AI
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


def recommend_plants(ai: AI, catalog: list[CatalogPlant], answers: str) -> tuple[Recommendations, Usage]:
    return ai.ask(
        system=PROMPT + catalog_lines(catalog),
        text=answers,
        schema=Recommendations,
        effort=get_settings().recommend_effort,
        max_tokens=4000,
    )
