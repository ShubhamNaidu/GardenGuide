"""My Plants: create, list, read, update and delete the user's own plants, plus their care history.

    GET    /plants                 list my plants
    POST   /plants                 add one (from the catalog, or typed in)
    GET    /plants/{id}            one plant
    PATCH  /plants/{id}            change some fields
    DELETE /plants/{id}            delete it, with its tasks and history
    GET    /plants/{id}/events     its care history, newest first
    POST   /plants/{id}/events     log care ("watered", "repotted", a note...)

Ownership: every query filters by the logged-in user. Asking for someone else's plant gives
404, the same as a plant that doesn't exist, so ids can't be probed.
"""

from fastapi import APIRouter, HTTPException, Response, status
from sqlmodel import Session, col, select

from app.auth.deps import CurrentUser, SessionDep
from app.care import delete_plant_with_history, record_event
from app.models import CareEvent, CatalogPlant, Plant, User, utcnow
from app.schemas import CareEventCreate, CareEventOut, PlantCreate, PlantOut, PlantUpdate

router = APIRouter(prefix="/plants", tags=["plants"])


def get_owned_plant(session: Session, user: User, plant_id: int) -> Plant:
    """The plant, if it exists *and* belongs to this user. Otherwise 404."""
    plant = session.get(Plant, plant_id)
    if plant is None or plant.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Plant not found")
    return plant


def _get_catalog_plant(session: Session, catalog_id: int) -> CatalogPlant:
    entry = session.get(CatalogPlant, catalog_id)
    if entry is None:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, "Unknown catalog_id")
    return entry


@router.get("")
def list_plants(user: CurrentUser, session: SessionDep) -> list[PlantOut]:
    plants = session.exec(
        select(Plant).where(Plant.user_id == user.id).order_by(col(Plant.created_at).desc())
    ).all()
    return [PlantOut.from_plant(plant) for plant in plants]


@router.post("", status_code=status.HTTP_201_CREATED)
def create_plant(body: PlantCreate, user: CurrentUser, session: SessionDep) -> PlantOut:
    assert user.id is not None
    plant = Plant(user_id=user.id, **body.model_dump())

    if body.catalog_id is not None:
        entry = _get_catalog_plant(session, body.catalog_id)
        # Fill the gaps from the catalog. `model_fields_set` tells "not sent" apart from
        # "sent as null": null means "no watering reminders", so we keep it.
        if plant.species is None:
            plant.species = entry.common_name
        if "water_every_days" not in body.model_fields_set:
            plant.water_every_days = entry.water_every_days

    session.add(plant)
    session.commit()
    session.refresh(plant)
    return PlantOut.from_plant(plant)


@router.get("/{plant_id}")
def get_plant(plant_id: int, user: CurrentUser, session: SessionDep) -> PlantOut:
    return PlantOut.from_plant(get_owned_plant(session, user, plant_id))


@router.patch("/{plant_id}")
def update_plant(plant_id: int, body: PlantUpdate, user: CurrentUser, session: SessionDep) -> PlantOut:
    plant = get_owned_plant(session, user, plant_id)
    changes = body.model_dump(exclude_unset=True)
    for required in ("nickname", "placement"):  # these can be changed, but not cleared
        if required in changes and changes[required] is None:
            changes.pop(required)
    if changes.get("catalog_id") is not None:
        _get_catalog_plant(session, changes["catalog_id"])

    plant.sqlmodel_update(changes)
    plant.updated_at = utcnow()
    session.add(plant)
    session.commit()
    session.refresh(plant)
    return PlantOut.from_plant(plant)


@router.delete("/{plant_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_plant(plant_id: int, user: CurrentUser, session: SessionDep) -> Response:
    plant = get_owned_plant(session, user, plant_id)
    delete_plant_with_history(session, plant)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/{plant_id}/events")
def list_events(plant_id: int, user: CurrentUser, session: SessionDep) -> list[CareEventOut]:
    plant = get_owned_plant(session, user, plant_id)
    events = session.exec(
        select(CareEvent)
        .where(CareEvent.plant_id == plant.id)
        .order_by(col(CareEvent.happened_at).desc(), col(CareEvent.id).desc())
    ).all()
    return [CareEventOut.model_validate(event) for event in events]


@router.post("/{plant_id}/events", status_code=status.HTTP_201_CREATED)
def log_event(plant_id: int, body: CareEventCreate, user: CurrentUser, session: SessionDep) -> CareEventOut:
    plant = get_owned_plant(session, user, plant_id)
    event = record_event(session, plant, body.kind, note=body.note, happened_at=body.happened_at)
    session.commit()
    session.refresh(event)
    return CareEventOut.model_validate(event)
