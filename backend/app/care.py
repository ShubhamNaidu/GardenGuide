"""Plant-care rules, kept apart from the HTTP routes.

These are plain functions on purpose: the REST endpoints use them now, and in Phase 4/5 the
Garden Buddy agent's tools ("log that I watered the basil") will call the very same functions.
"""

from datetime import datetime, timedelta

from sqlmodel import Session, col, func, select

from app.images import delete_photo
from app.models import (
    CareEvent,
    CareEventKind,
    CareTask,
    CatalogPlant,
    ChatAction,
    ChatMessage,
    ChatSession,
    Plant,
    PlantAnalysis,
    TaskCategory,
    User,
    utcnow,
)

# Finishing one of these tasks also writes the matching entry into the plant's history.
TASK_TO_EVENT: dict[TaskCategory, CareEventKind] = {
    TaskCategory.water: CareEventKind.watered,
    TaskCategory.fertilize: CareEventKind.fertilized,
    TaskCategory.prune: CareEventKind.pruned,
    TaskCategory.repot: CareEventKind.repotted,
    TaskCategory.pest_control: CareEventKind.treated,
}


def next_water_at(plant: Plant) -> datetime | None:
    """When the plant should be watered next, or None if it has no watering schedule.

    If we don't know when it was last watered, it's due right away (from when it was added),
    so the Home screen asks the user to check it.
    """
    if plant.water_every_days is None:
        return None
    if plant.last_watered_at is None:
        return plant.created_at
    return plant.last_watered_at + timedelta(days=plant.water_every_days)


def record_event(
    session: Session,
    plant: Plant,
    kind: CareEventKind,
    note: str | None = None,
    happened_at: datetime | None = None,
) -> CareEvent:
    """Add an entry to the plant's history. Watering also moves the plant's watering clock.

    Doesn't commit, so the caller can save it together with other changes in one transaction.
    """
    assert plant.id is not None
    event = CareEvent(
        user_id=plant.user_id,
        plant_id=plant.id,
        kind=kind,
        note=note,
        happened_at=happened_at or utcnow(),
    )
    session.add(event)

    if kind == CareEventKind.watered:
        # Logging an *older* watering mustn't move the clock backwards.
        if plant.last_watered_at is None or event.happened_at > plant.last_watered_at:
            plant.last_watered_at = event.happened_at
            plant.updated_at = utcnow()
            session.add(plant)
    return event


def find_catalog_match(session: Session, common_name: str, scientific_name: str) -> CatalogPlant | None:
    """The catalog entry for an identified species, matched by scientific name, then common name.

    Only the first two words of the scientific name count ("Monstera deliciosa 'Thai'" ->
    "monstera deliciosa"), and case doesn't matter.
    """
    species = " ".join(scientific_name.lower().split()[:2])
    if species:
        match = session.exec(
            select(CatalogPlant).where(func.lower(CatalogPlant.scientific_name).startswith(species))
        ).first()
        if match:
            return match
    return session.exec(
        select(CatalogPlant).where(func.lower(CatalogPlant.common_name) == common_name.strip().lower())
    ).first()


def _delete_analyses(session: Session, analyses: list[PlantAnalysis]) -> None:
    for analysis in analyses:
        delete_photo(analysis.image_path)
        session.delete(analysis)


def delete_plant_with_history(session: Session, plant: Plant) -> None:
    """Delete a plant with its tasks, history, photo checks and photos. Doesn't commit."""
    for task in session.exec(select(CareTask).where(CareTask.plant_id == plant.id)).all():
        session.delete(task)
    for event in session.exec(select(CareEvent).where(CareEvent.plant_id == plant.id)).all():
        session.delete(event)
    _delete_analyses(session, list(session.exec(select(PlantAnalysis).where(PlantAnalysis.plant_id == plant.id))))
    delete_photo(plant.photo_path)
    # Send the child deletes first, so the plant is never deleted while rows still point to it
    # (SQLite doesn't check that by default, but Postgres in Phase 10 will).
    session.flush()
    session.delete(plant)


def delete_user_data(session: Session, user: User) -> None:
    """Delete everything a user owns, before deleting the account itself. Doesn't commit."""
    for action in session.exec(select(ChatAction).where(ChatAction.user_id == user.id)).all():
        session.delete(action)
    session.flush()
    for chat in session.exec(select(ChatSession).where(ChatSession.user_id == user.id)).all():
        for message in session.exec(select(ChatMessage).where(ChatMessage.session_id == chat.id)).all():
            session.delete(message)
        session.flush()
        session.delete(chat)
    for plant in session.exec(select(Plant).where(Plant.user_id == user.id)).all():
        delete_plant_with_history(session, plant)
    # Photo checks that were never saved to a plant.
    _delete_analyses(
        session,
        list(session.exec(select(PlantAnalysis).where(PlantAnalysis.user_id == user.id, col(PlantAnalysis.plant_id).is_(None)))),
    )
