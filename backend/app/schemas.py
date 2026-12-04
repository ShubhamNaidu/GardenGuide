"""Request/response shapes for the catalog, plants, tasks and care-history endpoints.

Why separate classes from the tables in models.py? The API shape and the DB shape aren't
the same thing: clients must not send `user_id` (we take it from the token), and responses
add computed fields like `next_water_at` that aren't stored anywhere.
"""

from datetime import UTC, datetime, timedelta
from typing import Annotated

from pydantic import AfterValidator, BaseModel, ConfigDict, Field, StringConstraints

from app.ai.schemas import PlantAnalysisResult
from app.care import next_water_at
from app.models import (
    CareEventKind,
    Difficulty,
    Humidity,
    LightLevel,
    MaturityStage,
    Placement,
    Plant,
    PlantCategory,
    PlantSize,
    TaskCategory,
    TaskPriority,
    TaskSource,
    utcnow,
)

Nickname = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
Species = Annotated[str, StringConstraints(strip_whitespace=True, max_length=120)]
Notes = Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)]
TaskTitle = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
WaterEveryDays = Annotated[int, Field(ge=1, le=90)]


def _not_in_future(value: datetime) -> datetime:
    if value.tzinfo is None:  # no time zone given: treat it as UTC, like the database does
        value = value.replace(tzinfo=UTC)
    # A few minutes of slack, because the phone's clock is rarely exactly in sync with ours.
    if value > utcnow() + timedelta(minutes=5):
        raise ValueError("can't be in the future")
    return value


PastTime = Annotated[datetime, AfterValidator(_not_in_future)]


# ---------------------------------------------------------------- catalog


class CatalogSeedEntry(BaseModel):
    """One entry in seed/catalog.json. Validating the file with this catches typos at startup."""

    model_config = ConfigDict(extra="forbid")

    slug: str = Field(pattern=r"^[a-z0-9-]+$", max_length=60)
    common_name: str = Field(min_length=1, max_length=80)
    scientific_name: str = Field(min_length=1, max_length=120)
    category: PlantCategory
    description: str = Field(min_length=1)
    difficulty: Difficulty
    light: LightLevel
    water_every_days: WaterEveryDays
    humidity: Humidity
    temp_min_c: int
    temp_max_c: int
    pet_safe: bool
    indoor: bool
    outdoor: bool
    edible: bool
    air_purifying: bool
    size: PlantSize
    tips: list[str] = Field(min_length=1)
    common_problems: list[str] = Field(min_length=1)


class CatalogPlantOut(CatalogSeedEntry):
    model_config = ConfigDict(from_attributes=True, extra="ignore")

    id: int


# ---------------------------------------------------------------- plants


class PlantCreate(BaseModel):
    nickname: Nickname
    # Set when the plant was added from the catalog ("Add to my garden").
    catalog_id: int | None = None
    species: Species | None = None
    placement: Placement = Placement.indoor
    maturity_stage: MaturityStage | None = None
    # Leave out to copy the catalog's value; send null for "no watering reminders".
    water_every_days: WaterEveryDays | None = None
    last_watered_at: PastTime | None = None
    notes: Notes | None = None


class PlantUpdate(BaseModel):
    """PATCH /plants/{id} - only the fields sent are changed. Send null to clear an optional field."""

    nickname: Nickname | None = None
    catalog_id: int | None = None
    species: Species | None = None
    placement: Placement | None = None
    maturity_stage: MaturityStage | None = None
    water_every_days: WaterEveryDays | None = None
    last_watered_at: PastTime | None = None
    notes: Notes | None = None


class PlantOut(BaseModel):
    id: int
    nickname: str
    catalog_id: int | None
    species: str | None
    placement: Placement
    maturity_stage: MaturityStage | None
    health_score: int | None
    health_status: str | None
    water_every_days: int | None
    last_watered_at: datetime | None
    # Computed, not stored: last watering + interval. The app compares it with "end of today".
    next_water_at: datetime | None
    notes: str | None
    # The photo itself is fetched separately (GET /plants/{id}/photo), only when there is one.
    has_photo: bool
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_plant(cls, plant: Plant) -> "PlantOut":
        assert plant.id is not None
        return cls(
            **plant.model_dump(exclude={"user_id", "photo_path"}),
            next_water_at=next_water_at(plant),
            has_photo=plant.photo_path is not None,
        )


# ---------------------------------------------------------------- tasks


class TaskCreate(BaseModel):
    plant_id: int
    title: TaskTitle
    category: TaskCategory = TaskCategory.other
    priority: TaskPriority = TaskPriority.medium
    due_at: datetime | None = None
    notes: Notes | None = None


class TaskUpdate(BaseModel):
    """PATCH /tasks/{id}. `done: true` ticks the task off, `done: false` re-opens it."""

    title: TaskTitle | None = None
    category: TaskCategory | None = None
    priority: TaskPriority | None = None
    due_at: datetime | None = None
    notes: Notes | None = None
    done: bool | None = None


class TaskOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    plant_id: int
    title: str
    category: TaskCategory
    priority: TaskPriority
    due_at: datetime | None
    done_at: datetime | None
    source: TaskSource
    notes: str | None
    created_at: datetime


# ---------------------------------------------------------------- care history


class CareEventCreate(BaseModel):
    kind: CareEventKind
    note: Notes | None = None
    happened_at: PastTime | None = None  # default: now


class CareEventOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    plant_id: int
    kind: CareEventKind
    note: str | None
    happened_at: datetime
    created_at: datetime


# ---------------------------------------------------------------- photo analysis (Phase 3)


class CatalogMatch(BaseModel):
    """The catalog entry the identified species matches, if any (gives a care guide)."""

    id: int
    common_name: str


class AnalysisOut(BaseModel):
    id: int
    plant_id: int | None
    note: str | None
    saved: bool
    created_at: datetime
    result: PlantAnalysisResult
    catalog_match: CatalogMatch | None
    # Shown in the app so you can see what each call costs.
    model: str
    input_tokens: int
    output_tokens: int
    estimated_cost_usd: float


class AnalysisSummary(BaseModel):
    """One line in a plant's list of photo checks."""

    id: int
    created_at: datetime
    health_score: int | None
    health_status: str | None
    species: str | None


class SaveAnalysisRequest(BaseModel):
    """Turn an analysis into a plant (new or existing) plus care tasks."""

    # Existing plant to update. Leave out to use the plant chosen before the analysis,
    # or to create a new plant when there was none.
    plant_id: int | None = None
    nickname: Nickname | None = None  # for a new plant; defaults to the species name
    placement: Placement | None = None  # for a new plant
    # Which of the suggested actions become tasks (indexes into result.actions).
    action_indexes: list[int] = Field(default_factory=list)


class SaveAnalysisOut(BaseModel):
    plant: PlantOut
    tasks_created: int


# ---------------------------------------------------------------- "Recommend for me" quiz


class RecommendRequest(BaseModel):
    """The quiz answers. Free-form strings, because they go straight into the prompt."""

    place: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
    light: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
    time_per_week: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
    has_pets: bool
    wants: list[Annotated[str, StringConstraints(strip_whitespace=True, max_length=40)]] = Field(
        default_factory=list, max_length=6
    )
    extra: Annotated[str, StringConstraints(strip_whitespace=True, max_length=300)] | None = None


class RecommendedPlantOut(BaseModel):
    plant: CatalogPlantOut
    reason: str


class RecommendOut(BaseModel):
    picks: list[RecommendedPlantOut]
    tip: str
    model: str
    input_tokens: int
    output_tokens: int
    estimated_cost_usd: float
