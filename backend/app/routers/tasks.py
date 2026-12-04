"""Care tasks: one-off to-dos for a plant ("Repot the monstera", due Saturday).

    GET    /tasks?status=open&plant_id=3   list (default: open tasks, soonest due first)
    POST   /tasks                          add one
    PATCH  /tasks/{id}                     edit, or tick off with {"done": true}
    DELETE /tasks/{id}                     remove

Regular watering isn't a task: it's worked out from each plant's `water_every_days`
(see `next_water_at` in care.py), so there's no endless list of "water" tasks to store.
"""

from enum import StrEnum
from typing import Annotated

from fastapi import APIRouter, HTTPException, Query, Response, status
from sqlmodel import Session, col, select

from app.auth.deps import CurrentUser, SessionDep
from app.care import TASK_TO_EVENT, record_event
from app.models import CareTask, User, utcnow
from app.routers.plants import get_owned_plant
from app.schemas import TaskCreate, TaskOut, TaskUpdate

router = APIRouter(prefix="/tasks", tags=["tasks"])


class TaskStatus(StrEnum):
    open = "open"
    done = "done"
    all = "all"


def _get_owned_task(session: Session, user: User, task_id: int) -> CareTask:
    task = session.get(CareTask, task_id)
    if task is None or task.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Task not found")
    return task


@router.get("")
def list_tasks(
    user: CurrentUser,
    session: SessionDep,
    # Called `status` in the URL; renamed here so it doesn't hide fastapi's `status` module.
    status_filter: Annotated[TaskStatus, Query(alias="status")] = TaskStatus.open,
    plant_id: int | None = None,
) -> list[TaskOut]:
    query = select(CareTask).where(CareTask.user_id == user.id)
    if plant_id is not None:
        query = query.where(CareTask.plant_id == plant_id)
    if status_filter == TaskStatus.open:
        query = query.where(col(CareTask.done_at).is_(None))
    elif status_filter == TaskStatus.done:
        query = query.where(col(CareTask.done_at).is_not(None))

    # Soonest due first; tasks without a due date go last ("is null" sorts False before True).
    query = query.order_by(
        col(CareTask.due_at).is_(None), col(CareTask.due_at), col(CareTask.created_at)
    )
    return [TaskOut.model_validate(task) for task in session.exec(query).all()]


@router.post("", status_code=status.HTTP_201_CREATED)
def create_task(body: TaskCreate, user: CurrentUser, session: SessionDep) -> TaskOut:
    assert user.id is not None
    plant = get_owned_plant(session, user, body.plant_id)  # can't add tasks to someone else's plant
    assert plant.id is not None
    task = CareTask(user_id=user.id, **body.model_dump())
    session.add(task)
    session.commit()
    session.refresh(task)
    return TaskOut.model_validate(task)


@router.patch("/{task_id}")
def update_task(task_id: int, body: TaskUpdate, user: CurrentUser, session: SessionDep) -> TaskOut:
    task = _get_owned_task(session, user, task_id)
    changes = body.model_dump(exclude_unset=True, exclude={"done"})
    for required in ("title", "category", "priority"):
        if required in changes and changes[required] is None:
            changes.pop(required)
    task.sqlmodel_update(changes)

    if body.done is True and task.done_at is None:
        task.done_at = utcnow()
        # Ticking off "Repot the monstera" also adds "repotted" to the plant's history,
        # and a watering task resets the watering clock.
        kind = TASK_TO_EVENT.get(task.category)
        if kind is not None:
            plant = get_owned_plant(session, user, task.plant_id)
            record_event(session, plant, kind, note=task.title, happened_at=task.done_at)
    elif body.done is False:
        # Re-opening a task leaves the history alone: the care may really have happened.
        task.done_at = None

    session.add(task)
    session.commit()
    session.refresh(task)
    return TaskOut.model_validate(task)


@router.delete("/{task_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_task(task_id: int, user: CurrentUser, session: SessionDep) -> Response:
    task = _get_owned_task(session, user, task_id)
    session.delete(task)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
