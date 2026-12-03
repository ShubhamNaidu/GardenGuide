"""A stand-in for the Anthropic client, so tests never call the real API.

It records every request (so tests can check what we *sent* to Claude) and returns whatever
answer the test set up, shaped like the SDK's parsed response.
"""

from collections.abc import Iterator
from types import SimpleNamespace
from typing import Any

import pytest

from app.ai.client import ClaudeAI
from app.ai.provider import get_ai
from app.ai.schemas import (
    Action,
    CareSummary,
    Health,
    HealthStatus,
    Issue,
    Likelihood,
    PlantAnalysisResult,
    Severity,
    SpeciesGuess,
)
from app.main import app
from app.models import MaturityStage, TaskCategory, TaskPriority


class FakeClaude:
    def __init__(self) -> None:
        self.calls: list[dict[str, Any]] = []
        self.reply: Any = None  # the parsed_output to return
        self.stop_reason = "end_turn"
        self.error: Exception | None = None
        self.beta = SimpleNamespace(messages=SimpleNamespace(parse=self._parse))

    def _parse(self, **kwargs: Any) -> SimpleNamespace:
        self.calls.append(kwargs)
        if self.error is not None:
            raise self.error
        return SimpleNamespace(
            stop_reason=self.stop_reason,
            parsed_output=self.reply if self.stop_reason == "end_turn" else None,
            model="claude-opus-5-5",
            usage=SimpleNamespace(input_tokens=1800, output_tokens=700, cache_read_input_tokens=0),
        )

    @property
    def last_text(self) -> str:
        """The text part of the last user message (the context we sent with the photo)."""
        content = self.calls[-1]["messages"][0]["content"]
        return content if isinstance(content, str) else next(b["text"] for b in content if b["type"] == "text")


@pytest.fixture
def fake_claude() -> Iterator[FakeClaude]:
    fake = FakeClaude()
    fake.reply = monstera_result()
    app.dependency_overrides[get_ai] = lambda: ClaudeAI(fake)
    yield fake
    app.dependency_overrides.pop(get_ai, None)


def monstera_result() -> PlantAnalysisResult:
    """A typical answer: a slightly overwatered monstera."""
    return PlantAnalysisResult(
        is_plant=True,
        image_quality_ok=True,
        retake_tip=None,
        species=SpeciesGuess(common_name="Monstera", scientific_name="Monstera deliciosa", confidence=0.92),
        alternatives=[SpeciesGuess(common_name="Split-leaf philodendron", scientific_name="Thaumatophyllum bipinnatifidum", confidence=0.05)],
        maturity_stage=MaturityStage.juvenile,
        health=Health(score=62, status=HealthStatus.stressed, summary="Mostly healthy, but the lower leaves are yellowing."),
        issues=[
            Issue(
                name="Overwatering",
                visual_evidence="Yellow lower leaves with dark, soft patches",
                likelihood=Likelihood.high,
                severity=Severity.moderate,
            )
        ],
        actions=[
            Action(title="Let the soil dry out", detail="Wait until the top 5 cm are dry before watering.", category=TaskCategory.check, priority=TaskPriority.high, due_in_days=0),
            Action(title="Move closer to a window", detail="Bright, indirect light helps it recover.", category=TaskCategory.other, priority=TaskPriority.medium, due_in_days=1),
            Action(title="Repot into a pot with drainage", detail="Use a chunky aroid mix.", category=TaskCategory.repot, priority=TaskPriority.low, due_in_days=14),
        ],
        care_summary=CareSummary(water="When the top 5 cm are dry", light="Bright, indirect", humidity="Medium", temperature="18-30 °C"),
        toxicity_note="Toxic to cats and dogs if chewed.",
        needs_expert=False,
        trend_note=None,
    )


def not_a_plant_result() -> PlantAnalysisResult:
    return PlantAnalysisResult(
        is_plant=False,
        image_quality_ok=True,
        retake_tip="This looks like a cup of tea. Point the camera at your plant's leaves.",
        species=None,
        alternatives=[],
        maturity_stage=None,
        health=None,
        issues=[],
        actions=[],
        care_summary=None,
        toxicity_note=None,
        needs_expert=False,
        trend_note=None,
    )
