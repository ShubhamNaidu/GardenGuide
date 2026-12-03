"""Database tables.

Phase 1: User.  Phase 2: CatalogPlant, Plant, CareTask, CareEvent.
Analyses and chats arrive in later phases.

Every row that belongs to a person has a `user_id`, and every endpoint filters by it,
so one user can never see or change another user's plants.
"""

from datetime import UTC, datetime
from enum import StrEnum

from sqlalchemy import JSON, DateTime, TypeDecorator
from sqlmodel import Field, SQLModel


def utcnow() -> datetime:
    return datetime.now(UTC)


class UTCDateTime(TypeDecorator[datetime]):
    """A datetime column that always comes back with a time zone (UTC).

    SQLite has no time-zone support: it stores "2026-12-02 10:00:00" and returns a *naive*
    datetime. FastAPI would then send "2026-12-02T10:00:00" (no "Z"), and the phone would
    read it as local time, so "watered at 10:00 UTC" would show as 10:00 in India.
    This type stores UTC and hands back an aware UTC datetime, so the JSON ends in "Z".
    """

    impl = DateTime
    cache_ok = True

    def process_bind_param(self, value: datetime | None, dialect: object) -> datetime | None:
        if value is None:
            return None
        if value.tzinfo is None:  # treat naive input as UTC
            value = value.replace(tzinfo=UTC)
        return value.astimezone(UTC).replace(tzinfo=None)

    def process_result_value(self, value: datetime | None, dialect: object) -> datetime | None:
        return value.replace(tzinfo=UTC) if value is not None else None


# ---------------------------------------------------------------- users


class ExperienceLevel(StrEnum):
    beginner = "beginner"
    intermediate = "intermediate"
    expert = "expert"


class User(SQLModel, table=True):
    id: int | None = Field(default=None, primary_key=True)
    email: str = Field(index=True, unique=True, max_length=254)
    # We store only a slow, salted hash (Argon2) - never the password itself.
    password_hash: str
    name: str = Field(max_length=80)
    # Profile details the AI uses later for advice (climate, pets, experience).
    location: str | None = Field(default=None, max_length=120)
    has_pets: bool = False
    experience_level: ExperienceLevel = ExperienceLevel.beginner
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)


# ---------------------------------------------------------------- catalog (shared reference data)


class PlantCategory(StrEnum):
    houseplant = "houseplant"
    succulent = "succulent"
    herb = "herb"
    vegetable = "vegetable"
    fruit = "fruit"
    flower = "flower"


class Difficulty(StrEnum):
    easy = "easy"
    medium = "medium"
    hard = "hard"


class LightLevel(StrEnum):
    low = "low"  # survives a few metres from a window
    medium = "medium"  # near a window, little direct sun
    bright = "bright"  # bright indirect light, maybe a little morning sun
    full_sun = "full_sun"  # 6+ hours of direct sun


class Humidity(StrEnum):
    low = "low"
    medium = "medium"
    high = "high"


class PlantSize(StrEnum):
    small = "small"  # under ~30 cm: a windowsill
    medium = "medium"  # ~30 cm to 1 m
    large = "large"  # over 1 m


class CatalogPlant(SQLModel, table=True):
    """One kind of plant, loaded from backend/seed/catalog.json at startup. Same for every user."""

    id: int | None = Field(default=None, primary_key=True)
    # A stable text id ("snake-plant"). The seed loader matches on it, so editing the JSON
    # updates rows in place and the numeric ids that plants point to never change.
    slug: str = Field(index=True, unique=True, max_length=60)
    common_name: str = Field(index=True, max_length=80)
    scientific_name: str = Field(max_length=120)
    category: PlantCategory
    description: str
    difficulty: Difficulty
    light: LightLevel
    water_every_days: int  # a starting point; the real rule is "when the top few cm of soil are dry"
    humidity: Humidity
    temp_min_c: int
    temp_max_c: int
    pet_safe: bool  # generally considered non-toxic to cats and dogs
    indoor: bool
    outdoor: bool
    edible: bool
    air_purifying: bool
    size: PlantSize
    # Lists are stored as JSON text in one column. Fine for small lists we never search inside.
    tips: list[str] = Field(default_factory=list, sa_type=JSON)
    common_problems: list[str] = Field(default_factory=list, sa_type=JSON)


# ---------------------------------------------------------------- the user's own garden


class Placement(StrEnum):
    indoor = "indoor"
    outdoor = "outdoor"


class MaturityStage(StrEnum):
    seedling = "seedling"
    juvenile = "juvenile"
    mature = "mature"
    flowering = "flowering"
    fruiting = "fruiting"
    dormant = "dormant"


class Plant(SQLModel, table=True):
    """A plant someone actually owns ("Monty the monstera on the balcony")."""

    id: int | None = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    catalog_id: int | None = Field(default=None, foreign_key="catalogplant.id")
    nickname: str = Field(max_length=60)
    species: str | None = Field(default=None, max_length=120)
    placement: Placement = Placement.indoor
    maturity_stage: MaturityStage | None = None
    # Filled in by the photo analysis in Phase 3. They're here now so the table doesn't
    # need a migration later.
    health_score: int | None = None  # 0-100
    health_status: str | None = Field(default=None, max_length=40)
    photo_path: str | None = Field(default=None, max_length=255)
    water_every_days: int | None = None  # None = no watering reminders
    last_watered_at: datetime | None = Field(default=None, sa_type=UTCDateTime)
    notes: str | None = Field(default=None, max_length=1000)
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)
    updated_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)


class TaskCategory(StrEnum):
    water = "water"
    fertilize = "fertilize"
    prune = "prune"
    repot = "repot"
    pest_control = "pest_control"
    check = "check"
    other = "other"


class TaskPriority(StrEnum):
    low = "low"
    medium = "medium"
    high = "high"


class TaskSource(StrEnum):
    user = "user"  # typed in by the person
    ai = "ai"  # suggested by the photo analysis (Phase 3) or Garden Buddy (Phase 4)


class CareTask(SQLModel, table=True):
    """A to-do for one plant, e.g. "Repot into a bigger pot" due Saturday."""

    id: int | None = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    plant_id: int = Field(foreign_key="plant.id", index=True)
    title: str = Field(max_length=120)
    category: TaskCategory = TaskCategory.other
    priority: TaskPriority = TaskPriority.medium
    due_at: datetime | None = Field(default=None, sa_type=UTCDateTime)
    done_at: datetime | None = Field(default=None, sa_type=UTCDateTime)  # None = still open
    source: TaskSource = TaskSource.user
    notes: str | None = Field(default=None, max_length=1000)
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)


class PlantAnalysis(SQLModel, table=True):
    """One photo check: the photo, the user's note, and what Claude said about it.

    `result_json` holds the whole structured answer (see ai/schemas.py). Keeping every
    analysis lets the next one compare ("better than 5 days ago") and, in Phase 9, lets us
    measure how accurate the AI is.
    """

    id: int | None = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    # The plant it's about: chosen before the analysis, or set when it's saved as a new plant.
    plant_id: int | None = Field(default=None, foreign_key="plant.id", index=True)
    image_path: str = Field(max_length=255)  # relative to the upload folder
    note: str | None = Field(default=None, max_length=500)
    result_json: dict = Field(default_factory=dict, sa_type=JSON)
    # Cost bookkeeping: which model answered and how many tokens it used.
    model: str = Field(max_length=60)
    input_tokens: int = 0
    output_tokens: int = 0
    saved_at: datetime | None = Field(default=None, sa_type=UTCDateTime)  # None = not saved yet
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)


class CareEventKind(StrEnum):
    watered = "watered"
    fertilized = "fertilized"
    pruned = "pruned"
    repotted = "repotted"
    treated = "treated"  # pests or disease
    note = "note"  # an observation: "new leaf!", "brown tips"


class CareEvent(SQLModel, table=True):
    """Something that happened to a plant. Together these form the plant's history,
    which the AI reads later to spot trends ("you watered every 2 days - too often")."""

    id: int | None = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    plant_id: int = Field(foreign_key="plant.id", index=True)
    kind: CareEventKind
    note: str | None = Field(default=None, max_length=1000)
    happened_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)


# ---------------------------------------------------------------- Garden Buddy chat (Phase 4)


class ChatSession(SQLModel, table=True):
    """One conversation. "New chat" starts another; the app shows the newest."""

    id: int | None = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)


class ChatMessage(SQLModel, table=True):
    id: int | None = Field(default=None, primary_key=True)
    session_id: int = Field(foreign_key="chatsession.id", index=True)
    role: str = Field(max_length=10)  # "user" or "model"
    text: str
    had_photo: bool = False  # the photo itself isn't kept
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)


class ChatAction(SQLModel, table=True):
    """A change Garden Buddy wants to make. Nothing happens until the user taps Confirm."""

    id: int | None = Field(default=None, primary_key=True)
    session_id: int = Field(foreign_key="chatsession.id", index=True)
    message_id: int | None = Field(default=None, foreign_key="chatmessage.id")  # the reply it's shown under
    user_id: int = Field(foreign_key="user.id", index=True)
    plant_id: int
    kind: str = Field(max_length=20)  # "task" or "care"
    label: str = Field(max_length=300)
    args: dict = Field(default_factory=dict, sa_type=JSON)
    status: str = Field(default="pending", max_length=10)  # pending | confirmed | dismissed
    created_at: datetime = Field(default_factory=utcnow, sa_type=UTCDateTime)
