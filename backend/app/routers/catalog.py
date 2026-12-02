"""GET /catalog and /catalog/{id} - the shared list of beginner-friendly plants.

The catalog is the same for everyone and holds nothing private, so it doesn't need a login.
Filters are plain query parameters, e.g.  /catalog?pet_safe=true&light=low&q=palm
"""

from typing import Annotated

from fastapi import APIRouter, HTTPException, Query, status
from sqlmodel import col, or_, select

from app.auth.deps import SessionDep
from app.models import CatalogPlant, Difficulty, LightLevel, Placement, PlantCategory, PlantSize
from app.schemas import CatalogPlantOut

router = APIRouter(prefix="/catalog", tags=["catalog"])


@router.get("")
def list_catalog(
    session: SessionDep,
    q: Annotated[str | None, Query(max_length=60, description="Search common or scientific name")] = None,
    category: PlantCategory | None = None,
    difficulty: Difficulty | None = None,
    light: LightLevel | None = None,
    placement: Annotated[Placement | None, Query(description="Plants that grow indoors / outdoors")] = None,
    pet_safe: bool | None = None,
    edible: bool | None = None,
    air_purifying: bool | None = None,
    size: PlantSize | None = None,
) -> list[CatalogPlantOut]:
    # Start with "everything" and add one WHERE clause per filter that was given.
    query = select(CatalogPlant)
    if q and q.strip():
        pattern = f"%{q.strip()}%"
        query = query.where(
            or_(col(CatalogPlant.common_name).ilike(pattern), col(CatalogPlant.scientific_name).ilike(pattern))
        )
    if category is not None:
        query = query.where(CatalogPlant.category == category)
    if difficulty is not None:
        query = query.where(CatalogPlant.difficulty == difficulty)
    if light is not None:
        query = query.where(CatalogPlant.light == light)
    if placement == Placement.indoor:
        query = query.where(col(CatalogPlant.indoor).is_(True))
    elif placement == Placement.outdoor:
        query = query.where(col(CatalogPlant.outdoor).is_(True))
    if pet_safe is not None:
        query = query.where(CatalogPlant.pet_safe == pet_safe)
    if edible is not None:
        query = query.where(CatalogPlant.edible == edible)
    if air_purifying is not None:
        query = query.where(CatalogPlant.air_purifying == air_purifying)
    if size is not None:
        query = query.where(CatalogPlant.size == size)

    rows = session.exec(query.order_by(col(CatalogPlant.common_name))).all()
    return [CatalogPlantOut.model_validate(row) for row in rows]


@router.get("/{catalog_id}")
def get_catalog_plant(catalog_id: int, session: SessionDep) -> CatalogPlantOut:
    row = session.get(CatalogPlant, catalog_id)
    if row is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such plant in the catalog")
    return CatalogPlantOut.model_validate(row)
