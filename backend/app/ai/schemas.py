"""The shapes Claude must answer in (structured outputs).

We pass these Pydantic classes to `client.beta.messages.parse(output_format=...)`. The SDK turns
them into a JSON schema, the API makes Claude's answer follow that schema exactly, and the SDK
parses the JSON back into these classes. So the app never has to pick facts out of free text.

Tips for schemas an LLM fills in:
- Field descriptions are instructions: Claude reads them, so say what you want in each field.
- Numeric limits like "0 to 100" go in the description, not as `ge=`/`le=` validators. The API
  doesn't enforce min/max, and a validator would turn a slightly-off answer into an error.
  We clamp the numbers in code instead (see `clamp_numbers`).
- Every field is required; "nothing to say" is `null` or an empty list, so the answer always
  has the same shape.
"""

from enum import StrEnum

from pydantic import BaseModel, Field

from app.models import MaturityStage, TaskCategory, TaskPriority


class HealthStatus(StrEnum):
    thriving = "thriving"
    healthy = "healthy"
    stressed = "stressed"
    sick = "sick"
    critical = "critical"


class Likelihood(StrEnum):
    low = "low"
    medium = "medium"
    high = "high"


class Severity(StrEnum):
    mild = "mild"
    moderate = "moderate"
    severe = "severe"


class SpeciesGuess(BaseModel):
    common_name: str = Field(description="Everyday name, e.g. 'Monstera' or 'Holy basil (tulsi)'")
    scientific_name: str = Field(description="Botanical name, e.g. 'Monstera deliciosa'")
    confidence: float = Field(description="How sure you are, from 0.0 to 1.0. Be honest; photos can mislead.")


class Health(BaseModel):
    score: int = Field(description="0 (dying) to 100 (perfect), judged only from what is visible")
    status: HealthStatus
    summary: str = Field(description="One plain sentence a beginner understands")


class Issue(BaseModel):
    name: str = Field(description="Short name, e.g. 'Overwatering' or 'Spider mites'")
    visual_evidence: str = Field(description="What in the photo points to this, e.g. 'yellow lower leaves with soft stems'")
    likelihood: Likelihood
    severity: Severity


class Action(BaseModel):
    title: str = Field(description="Short imperative to-do, under 60 characters, e.g. 'Let the soil dry out'")
    detail: str = Field(description="One or two sentences on how to do it, for a beginner")
    category: TaskCategory
    priority: TaskPriority
    due_in_days: int = Field(description="When to do it: 0 = today, 1 = tomorrow, 7 = in a week")


class CareSummary(BaseModel):
    water: str
    light: str
    humidity: str
    temperature: str


class PlantAnalysisResult(BaseModel):
    is_plant: bool = Field(description="False if the photo doesn't show a plant")
    image_quality_ok: bool = Field(description="False if the photo is too blurry, dark or far away to judge")
    retake_tip: str | None = Field(description="If the photo isn't good enough: how to take a better one. Otherwise null.")
    species: SpeciesGuess | None = Field(description="Best guess, or null if not a plant")
    alternatives: list[SpeciesGuess] = Field(description="Other likely species when unsure (0-3)")
    maturity_stage: MaturityStage | None
    health: Health | None
    issues: list[Issue] = Field(description="Problems you can actually see, most likely first. Empty if none.")
    actions: list[Action] = Field(description="1-5 concrete next steps, most important first. Empty if not a plant.")
    care_summary: CareSummary | None = Field(description="Short care basics for this species")
    toxicity_note: str | None = Field(description="Toxicity to pets or children if relevant, else null")
    needs_expert: bool = Field(description="True if this looks serious or uncertain enough to ask a nursery or plant expert")
    trend_note: str | None = Field(description="If a previous check is given: better, worse or same, and why. Else null.")


def clamp_numbers(result: PlantAnalysisResult) -> PlantAnalysisResult:
    """Keep numbers inside their ranges, in case the model drifts slightly."""
    for guess in [result.species, *result.alternatives]:
        if guess is not None:
            guess.confidence = min(max(guess.confidence, 0.0), 1.0)
    if result.health is not None:
        result.health.score = min(max(result.health.score, 0), 100)
    for action in result.actions:
        action.due_in_days = min(max(action.due_in_days, 0), 365)
    return result


# ---------------------------------------------------------------- "Recommend for me" quiz


class RecommendedPlant(BaseModel):
    slug: str = Field(description="The slug of a plant from the catalog list, copied exactly")
    reason: str = Field(description="One or two sentences on why it suits this person")


class Recommendations(BaseModel):
    picks: list[RecommendedPlant] = Field(description="3 to 5 plants from the catalog, best match first")
    tip: str = Field(description="One short, practical tip for this person's situation")
