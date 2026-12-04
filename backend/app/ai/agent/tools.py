"""What Garden Buddy can do. Each tool is a normal Python function plus a description for the AI.

The AI never sees or chooses a user id: we fill in the logged-in user ourselves. The two
"propose" tools don't change the garden; they create a ChatAction the user must confirm.
"""

from collections.abc import Callable
from dataclasses import dataclass
from datetime import timedelta
from typing import Literal

from pydantic import BaseModel, ConfigDict
from sqlmodel import Session, col, or_, select

from app.care import next_water_at, record_event
from app.models import (
    CareEvent,
    CareEventKind,
    CareTask,
    CatalogPlant,
    ChatAction,
    Plant,
    TaskCategory,
    TaskSource,
    utcnow,
)


@dataclass
class ToolContext:
    session: Session
    user_id: int
    chat_id: int
    actions: list[ChatAction]


class Args(BaseModel):
    model_config = ConfigDict(extra="ignore")


class NoArgs(Args):
    pass


class PlantArgs(Args):
    plant_id: int


class SearchArgs(Args):
    query: str


class ReminderArgs(PlantArgs):
    title: str
    category: TaskCategory
    due_in_days: int


class CareArgs(PlantArgs):
    kind: CareEventKind
    note: str


def owned_plant(session: Session, user_id: int, plant_id: int) -> Plant:
    plant = session.get(Plant, plant_id)
    if plant is None or plant.user_id != user_id:
        raise ValueError("No such plant. Use list_my_plants to find the right id.")
    return plant


def _summary(plant: Plant) -> dict:
    due = next_water_at(plant)
    return {
        "plant_id": plant.id,
        "nickname": plant.nickname,
        "species": plant.species,
        "placement": plant.placement,
        "health_score": plant.health_score,
        "health_status": plant.health_status,
        "last_watered": str(plant.last_watered_at) if plant.last_watered_at else None,
        "next_watering": str(due) if due else None,
    }


def list_my_plants(ctx: ToolContext, _: NoArgs) -> dict:
    plants = ctx.session.exec(select(Plant).where(Plant.user_id == ctx.user_id)).all()
    return {"plants": [_summary(p) for p in plants]}


def get_plant_details(ctx: ToolContext, args: PlantArgs) -> dict:
    plant = owned_plant(ctx.session, ctx.user_id, args.plant_id)
    events = ctx.session.exec(
        select(CareEvent)
        .where(CareEvent.plant_id == plant.id)
        .order_by(col(CareEvent.happened_at).desc())
        .limit(15)
    ).all()
    guide = ctx.session.get(CatalogPlant, plant.catalog_id) if plant.catalog_id else None
    return {
        **_summary(plant),
        "notes": plant.notes,
        "history": [{"what": e.kind, "when": str(e.happened_at), "note": e.note} for e in events],
        "care_guide": guide.model_dump(mode="json") if guide else None,
    }


def list_tasks(ctx: ToolContext, _: NoArgs) -> dict:
    tasks = ctx.session.exec(
        select(CareTask).where(CareTask.user_id == ctx.user_id, col(CareTask.done_at).is_(None))
    ).all()
    return {"tasks": [{"plant_id": t.plant_id, "title": t.title, "due": str(t.due_at)} for t in tasks]}


def search_catalog(ctx: ToolContext, args: SearchArgs) -> dict:
    like = f"%{args.query.strip()}%"
    plants = ctx.session.exec(
        select(CatalogPlant)
        .where(or_(col(CatalogPlant.common_name).ilike(like), col(CatalogPlant.scientific_name).ilike(like)))
        .limit(5)
    ).all()
    return {"plants": [p.model_dump(mode="json") for p in plants]}


def _propose(ctx: ToolContext, plant: Plant, kind: Literal["task", "care"], label: str, args: dict) -> dict:
    action = ChatAction(
        session_id=ctx.chat_id, user_id=ctx.user_id, plant_id=plant.id, kind=kind, label=label[:300], args=args
    )
    ctx.session.add(action)
    ctx.session.commit()
    ctx.session.refresh(action)
    ctx.actions.append(action)
    return {"status": "Not done yet. The user sees a Confirm button."}


def propose_reminder(ctx: ToolContext, args: ReminderArgs) -> dict:
    plant = owned_plant(ctx.session, ctx.user_id, args.plant_id)
    args.title = args.title.strip()[:120] or "Reminder"
    args.due_in_days = min(max(args.due_in_days, 0), 365)
    when = {0: "today", 1: "tomorrow"}.get(args.due_in_days, f"in {args.due_in_days} days")
    return _propose(
        ctx, plant, "task", f"Add reminder for {plant.nickname}: {args.title} ({when})", args.model_dump(mode="json")
    )


def propose_care_log(ctx: ToolContext, args: CareArgs) -> dict:
    plant = owned_plant(ctx.session, ctx.user_id, args.plant_id)
    args.note = args.note.strip()[:200]
    label = f"Log for {plant.nickname}: {args.kind}" + (f" ({args.note})" if args.note else "")
    return _propose(ctx, plant, "care", label, args.model_dump(mode="json"))


def run_action(session: Session, action: ChatAction) -> None:
    """The user tapped Confirm: now really make the change. Doesn't commit."""
    plant = owned_plant(session, action.user_id, action.plant_id)
    if action.kind == "task":
        args = ReminderArgs.model_validate(action.args)
        session.add(
            CareTask(
                user_id=action.user_id,
                plant_id=action.plant_id,
                title=args.title,
                category=args.category,
                due_at=utcnow() + timedelta(days=args.due_in_days),
                source=TaskSource.ai,
            )
        )
    else:
        args = CareArgs.model_validate(action.args)
        record_event(session, plant, args.kind, note=args.note or None)


@dataclass
class Tool:
    description: str
    args: type[Args]
    run: Callable[[ToolContext, Args], dict]
    chip: str  # shown in the app while it runs


TOOLS: dict[str, Tool] = {
    "list_my_plants": Tool("List the user's own plants with ids, health and watering.", NoArgs, list_my_plants, "Checking your plants"),
    "get_plant_details": Tool("One plant's care history, notes and care guide.", PlantArgs, get_plant_details, "Reading its history"),
    "list_tasks": Tool("The user's open care tasks.", NoArgs, list_tasks, "Checking your tasks"),
    "search_catalog": Tool("Search the app's plant catalog by name.", SearchArgs, search_catalog, "Searching the catalog"),
    "propose_reminder": Tool("Offer to add a reminder. The user must confirm.", ReminderArgs, propose_reminder, "Preparing a reminder"),
    "propose_care_log": Tool("Offer to log care that happened now. The user must confirm. note may be empty.", CareArgs, propose_care_log, "Preparing a care log"),
}


def run_tool(ctx: ToolContext, name: str, args: dict) -> dict:
    """Run a tool the AI asked for. Errors go back to the AI so it can correct itself."""
    tool = TOOLS.get(name)
    if tool is None:
        return {"error": f"Unknown tool {name}"}
    try:
        return tool.run(ctx, tool.args.model_validate(args))
    except ValueError as error:  # includes bad arguments
        return {"error": str(error)[:500]}
