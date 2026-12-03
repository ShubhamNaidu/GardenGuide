"""Plant photo checks.

    POST /analysis                  upload a photo (+ note, + which plant) -> Claude's analysis
    GET  /analysis/{id}             read an analysis again
    GET  /analysis/{id}/photo       the photo that was analyzed (JPEG)
    POST /analysis/{id}/save        create or update the plant and add the chosen actions as tasks
    GET  /plants/{id}/analyses      a plant's photo checks, newest first
    GET  /plants/{id}/photo         a plant's latest photo

The steps for POST /analysis, in order:
1. check the upload (size, is it an image) and normalize it (images.py),
2. gather context: the gardener's profile, the plant's care history, its last photo check,
3. call Claude (ai/vision.py),
4. store the photo and the answer, so it can be saved, revisited and compared later.
"""

from datetime import UTC, timedelta
from typing import Annotated

import anthropic
from fastapi import APIRouter, File, Form, HTTPException, Response, UploadFile, status
from sqlmodel import Session, col, select

from app.ai.client import ClaudeDep, ai_error_to_http
from app.ai.schemas import PlantAnalysisResult
from app.ai.vision import PhotoContext, analyze_plant_photo
from app.auth.deps import CurrentUser, SessionDep
from app.care import find_catalog_match, record_event
from app.config import get_settings
from app.images import InvalidImageError, normalize_photo, read_photo, save_photo
from app.models import (
    CareEvent,
    CareEventKind,
    CareTask,
    Placement,
    Plant,
    PlantAnalysis,
    TaskSource,
    User,
    utcnow,
)
from app.routers.plants import get_owned_plant
from app.schemas import (
    AnalysisOut,
    AnalysisSummary,
    CatalogMatch,
    PlantOut,
    SaveAnalysisOut,
    SaveAnalysisRequest,
)

router = APIRouter(tags=["analysis"])

JPEG = "image/jpeg"


# ---------------------------------------------------------------- helpers


def _get_owned_analysis(session: Session, user: User, analysis_id: int) -> PlantAnalysis:
    analysis = session.get(PlantAnalysis, analysis_id)
    if analysis is None or analysis.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Analysis not found")
    return analysis


def _days_ago(when, now) -> str:
    days = (now.date() - when.astimezone(UTC).date()).days
    return "today" if days == 0 else ("yesterday" if days == 1 else f"{days} days ago")


def _gather_context(session: Session, user: User, plant: Plant | None, note: str | None) -> PhotoContext:
    """Collect what we know about the gardener and the plant, for Claude to use."""
    now = utcnow()
    ctx = PhotoContext(
        today=now,
        experience_level=user.experience_level,
        location=user.location,
        has_pets=user.has_pets,
        note=note,
    )
    if plant is None:
        return ctx

    ctx.plant_nickname = plant.nickname
    ctx.plant_species = plant.species
    ctx.placement = plant.placement
    ctx.water_every_days = plant.water_every_days
    if plant.last_watered_at:
        ctx.last_watered = _days_ago(plant.last_watered_at, now)

    # The last few care events, except waterings (already covered above).
    events = session.exec(
        select(CareEvent)
        .where(CareEvent.plant_id == plant.id, CareEvent.kind != CareEventKind.watered)
        .order_by(col(CareEvent.happened_at).desc())
        .limit(5)
    ).all()
    ctx.recent_care = [
        f"{event.kind} {_days_ago(event.happened_at, now)}" + (f" ({event.note})" if event.note else "")
        for event in events
    ]

    # The previous photo check, so Claude can say whether things got better or worse.
    previous = session.exec(
        select(PlantAnalysis)
        .where(PlantAnalysis.plant_id == plant.id)
        .order_by(col(PlantAnalysis.created_at).desc())
    ).first()
    if previous is not None:
        old = PlantAnalysisResult.model_validate(previous.result_json)
        if old.health is not None:
            issues = ", ".join(issue.name for issue in old.issues) or "no issues"
            ctx.previous_check = (
                f"{_days_ago(previous.created_at, now)}: health {old.health.score}/100 "
                f"({old.health.status}), {issues}."
            )
    return ctx


def _to_out(session: Session, analysis: PlantAnalysis) -> AnalysisOut:
    assert analysis.id is not None
    result = PlantAnalysisResult.model_validate(analysis.result_json)
    match = None
    if result.is_plant and result.species is not None:
        entry = find_catalog_match(session, result.species.common_name, result.species.scientific_name)
        if entry is not None and entry.id is not None:
            match = CatalogMatch(id=entry.id, common_name=entry.common_name)

    settings = get_settings()
    cost = (
        analysis.input_tokens * settings.claude_input_usd_per_mtok
        + analysis.output_tokens * settings.claude_output_usd_per_mtok
    ) / 1_000_000
    return AnalysisOut(
        id=analysis.id,
        plant_id=analysis.plant_id,
        note=analysis.note,
        saved=analysis.saved_at is not None,
        created_at=analysis.created_at,
        result=result,
        catalog_match=match,
        model=analysis.model,
        input_tokens=analysis.input_tokens,
        output_tokens=analysis.output_tokens,
        estimated_cost_usd=round(cost, 4),
    )


# ---------------------------------------------------------------- endpoints


@router.post("/analysis", status_code=status.HTTP_201_CREATED)
def analyze_photo(
    user: CurrentUser,
    session: SessionDep,
    claude: ClaudeDep,
    photo: Annotated[UploadFile, File(description="JPEG, PNG or HEIC photo of the plant")],
    note: Annotated[str | None, Form(max_length=500)] = None,
    plant_id: Annotated[int | None, Form(description="Your plant this photo is of, if any")] = None,
) -> AnalysisOut:
    assert user.id is not None
    plant = get_owned_plant(session, user, plant_id) if plant_id is not None else None

    # 1. Check and normalize the photo. Read one byte past the limit to detect big files.
    max_bytes = get_settings().max_upload_mb * 1024 * 1024
    raw = photo.file.read(max_bytes + 1)
    if len(raw) > max_bytes:
        raise HTTPException(status.HTTP_413_CONTENT_TOO_LARGE, f"Photos can be at most {get_settings().max_upload_mb} MB.")
    try:
        jpeg = normalize_photo(raw)
    except InvalidImageError as error:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(error)) from error

    # 2 + 3. Gather context and ask Claude.
    context = _gather_context(session, user, plant, note.strip() if note and note.strip() else None)
    try:
        result, usage = analyze_plant_photo(claude, jpeg, context)
    except anthropic.APIError as error:
        raise ai_error_to_http(error) from error

    # 4. Keep the photo and the answer.
    analysis = PlantAnalysis(
        user_id=user.id,
        plant_id=plant.id if plant else None,
        image_path=save_photo(user.id, jpeg),
        note=context.note,
        result_json=result.model_dump(mode="json"),
        model=usage.model,
        input_tokens=usage.input_tokens,
        output_tokens=usage.output_tokens,
    )
    session.add(analysis)
    session.commit()
    session.refresh(analysis)
    return _to_out(session, analysis)


@router.get("/analysis/{analysis_id}")
def get_analysis(analysis_id: int, user: CurrentUser, session: SessionDep) -> AnalysisOut:
    return _to_out(session, _get_owned_analysis(session, user, analysis_id))


@router.get("/analysis/{analysis_id}/photo", response_class=Response, responses={200: {"content": {JPEG: {}}}})
def get_analysis_photo(analysis_id: int, user: CurrentUser, session: SessionDep) -> Response:
    analysis = _get_owned_analysis(session, user, analysis_id)
    return Response(content=read_photo(analysis.image_path), media_type=JPEG)


@router.post("/analysis/{analysis_id}/save")
def save_analysis(
    analysis_id: int, body: SaveAnalysisRequest, user: CurrentUser, session: SessionDep
) -> SaveAnalysisOut:
    assert user.id is not None
    analysis = _get_owned_analysis(session, user, analysis_id)
    if analysis.saved_at is not None:
        raise HTTPException(status.HTTP_409_CONFLICT, "This photo check is already saved.")
    result = PlantAnalysisResult.model_validate(analysis.result_json)
    if not result.is_plant or result.species is None:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, "This photo isn't of a plant, so there's nothing to save.")
    if any(i < 0 or i >= len(result.actions) for i in body.action_indexes):
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, "Unknown action index.")

    now = utcnow()
    catalog = find_catalog_match(session, result.species.common_name, result.species.scientific_name)
    target_id = body.plant_id if body.plant_id is not None else analysis.plant_id

    if target_id is not None:
        # Update an existing plant with what the photo showed.
        plant = get_owned_plant(session, user, target_id)
        plant.species = plant.species or result.species.common_name
        if plant.catalog_id is None and catalog is not None:
            plant.catalog_id = catalog.id
            plant.water_every_days = plant.water_every_days or catalog.water_every_days
    else:
        # A new plant, named after the species unless the user picked a nickname.
        plant = Plant(
            user_id=user.id,
            nickname=body.nickname or result.species.common_name[:60],
            species=result.species.common_name,
            catalog_id=catalog.id if catalog else None,
            placement=body.placement or (Placement.outdoor if catalog and not catalog.indoor else Placement.indoor),
            water_every_days=catalog.water_every_days if catalog else None,
        )

    if result.maturity_stage is not None:
        plant.maturity_stage = result.maturity_stage
    if result.health is not None:
        plant.health_score = result.health.score
        plant.health_status = result.health.status
    plant.photo_path = analysis.image_path  # the newest photo becomes the plant's picture
    plant.updated_at = now
    session.add(plant)
    session.flush()  # gives a new plant its id
    assert plant.id is not None

    # The chosen actions become tasks, marked as suggested by the AI.
    for index in body.action_indexes:
        action = result.actions[index]
        session.add(
            CareTask(
                user_id=user.id,
                plant_id=plant.id,
                title=action.title[:120],
                category=action.category,
                priority=action.priority,
                due_at=now + timedelta(days=action.due_in_days),
                source=TaskSource.ai,
                notes=action.detail[:1000],
            )
        )

    # A line in the plant's history, so the timeline shows each photo check.
    summary = "Photo check"
    if result.health is not None:
        summary += f": health {result.health.score}/100 ({result.health.status})"
    record_event(session, plant, CareEventKind.note, note=summary, happened_at=now)

    analysis.plant_id = plant.id
    analysis.saved_at = now
    session.add(analysis)
    session.commit()
    session.refresh(plant)
    return SaveAnalysisOut(plant=PlantOut.from_plant(plant), tasks_created=len(body.action_indexes))


@router.get("/plants/{plant_id}/analyses")
def list_plant_analyses(plant_id: int, user: CurrentUser, session: SessionDep) -> list[AnalysisSummary]:
    plant = get_owned_plant(session, user, plant_id)
    analyses = session.exec(
        select(PlantAnalysis)
        .where(PlantAnalysis.plant_id == plant.id)
        .order_by(col(PlantAnalysis.created_at).desc())
    ).all()
    summaries = []
    for analysis in analyses:
        assert analysis.id is not None
        result = PlantAnalysisResult.model_validate(analysis.result_json)
        summaries.append(
            AnalysisSummary(
                id=analysis.id,
                created_at=analysis.created_at,
                health_score=result.health.score if result.health else None,
                health_status=result.health.status if result.health else None,
                species=result.species.common_name if result.species else None,
            )
        )
    return summaries


@router.get("/plants/{plant_id}/photo", response_class=Response, responses={200: {"content": {JPEG: {}}}})
def get_plant_photo(plant_id: int, user: CurrentUser, session: SessionDep) -> Response:
    plant = get_owned_plant(session, user, plant_id)
    if plant.photo_path is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "This plant has no photo yet.")
    return Response(content=read_photo(plant.photo_path), media_type=JPEG)
