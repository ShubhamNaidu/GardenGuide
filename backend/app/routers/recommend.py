"""POST /catalog/recommend - the "Recommend for me" quiz.

The quiz answers become a short text, Claude picks plants from our catalog, and we keep only
picks whose slug really exists. Needs a login, because every call costs money.
"""

import anthropic
from fastapi import APIRouter
from sqlmodel import select

from app.ai.client import ClaudeDep, ai_error_to_http
from app.ai.recommend import recommend_plants
from app.auth.deps import CurrentUser, SessionDep
from app.models import CatalogPlant
from app.schemas import CatalogPlantOut, RecommendedPlantOut, RecommendOut, RecommendRequest

router = APIRouter(prefix="/catalog", tags=["catalog"])


def answers_text(body: RecommendRequest, experience_level: str, location: str | None) -> str:
    lines = [
        f"Where the plant will live: {body.place}",
        f"Light there: {body.light}",
        f"Time for plant care: {body.time_per_week}",
        f"Pets at home: {'yes' if body.has_pets else 'no'}",
        f"Experience: {experience_level}",
    ]
    if location:
        lines.append(f"Location: {location}")
    if body.wants:
        lines.append("They'd like: " + ", ".join(body.wants))
    if body.extra:
        lines.append(f"Anything else: {body.extra}")
    return "\n".join(lines)


@router.post("/recommend")
def recommend(body: RecommendRequest, user: CurrentUser, session: SessionDep, claude: ClaudeDep) -> RecommendOut:
    catalog = list(session.exec(select(CatalogPlant).order_by(CatalogPlant.slug)).all())
    try:
        result, usage = recommend_plants(claude, catalog, answers_text(body, user.experience_level, user.location))
    except anthropic.APIError as error:
        raise ai_error_to_http(error) from error

    by_slug = {plant.slug: plant for plant in catalog}
    picks: list[RecommendedPlantOut] = []
    for pick in result.picks:
        plant = by_slug.get(pick.slug.strip())
        # Ignore anything not in our catalog, a duplicate, or not pet-safe for a pet owner.
        if plant is None or any(p.plant.slug == plant.slug for p in picks):
            continue
        if body.has_pets and not plant.pet_safe:
            continue
        picks.append(RecommendedPlantOut(plant=CatalogPlantOut.model_validate(plant), reason=pick.reason))

    return RecommendOut(
        picks=picks,
        tip=result.tip,
        model=usage.model,
        input_tokens=usage.input_tokens,
        output_tokens=usage.output_tokens,
        estimated_cost_usd=usage.estimated_cost_usd,
    )
