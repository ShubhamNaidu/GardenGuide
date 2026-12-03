"""Plant photo analysis: one AI vision call with a structured answer.

The flow is: photo + context -> Claude -> `PlantAnalysisResult`. There's no agent or tool use
here; one well-prepared request is enough. Phase 4 builds the chat agent on top.
"""

from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

from app.ai.client import Usage
from app.ai.provider import AI
from app.ai.schemas import PlantAnalysisResult, clamp_numbers
from app.config import get_settings

SYSTEM_PROMPT = (Path(__file__).parent / "prompts" / "plant_analysis.md").read_text(encoding="utf-8")


@dataclass
class PhotoContext:
    """What we know besides the photo. More context means better, more personal advice."""

    today: datetime
    experience_level: str
    location: str | None = None
    has_pets: bool = False
    note: str | None = None
    # About the plant, if the user said which one it is:
    plant_nickname: str | None = None
    plant_species: str | None = None
    placement: str | None = None
    water_every_days: int | None = None
    last_watered: str | None = None  # e.g. "3 days ago"
    recent_care: list[str] = field(default_factory=list)  # e.g. ["repotted 2 weeks ago"]
    previous_check: str | None = None  # summary of the last analysis


def build_context_text(ctx: PhotoContext) -> str:
    """Turn the context into the plain text that goes next to the photo."""
    lines = [
        f"Today's date: {ctx.today:%Y-%m-%d}",
        f"Gardener: {ctx.experience_level}"
        + (f", in {ctx.location}" if ctx.location else ", location unknown")
        + (", has pets" if ctx.has_pets else ", no pets"),
    ]
    if ctx.plant_nickname:
        about = f'This is their plant "{ctx.plant_nickname}"'
        if ctx.plant_species:
            about += f" ({ctx.plant_species})"
        if ctx.placement:
            about += f", kept {ctx.placement}"
        lines.append(about + ".")
        if ctx.water_every_days:
            lines.append(f"They water it about every {ctx.water_every_days} days.")
        lines.append(f"Last watered: {ctx.last_watered or 'not recorded'}.")
        if ctx.recent_care:
            lines.append("Recent care: " + "; ".join(ctx.recent_care) + ".")
        if ctx.previous_check:
            lines.append(f"Previous photo check: {ctx.previous_check}")
    else:
        lines.append("This plant isn't in their list yet.")
    lines.append(f"Their note: {ctx.note}" if ctx.note else "They didn't add a note.")
    return "\n".join(lines)


def analyze_plant_photo(ai: AI, jpeg: bytes, ctx: PhotoContext) -> tuple[PlantAnalysisResult, Usage]:
    """Send the photo and context to the AI and get back a validated `PlantAnalysisResult`."""
    result, usage = ai.ask(
        system=SYSTEM_PROMPT,
        text=build_context_text(ctx),
        jpeg=jpeg,
        schema=PlantAnalysisResult,
        effort=get_settings().analysis_effort,
        max_tokens=16000,
    )
    return clamp_numbers(result), usage
