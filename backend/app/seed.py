"""Loads the plant catalog from backend/seed/catalog.json into the database.

Runs at every startup. It matches rows by `slug`, so:
- a new entry in the JSON is inserted,
- an edited entry is updated in place (its numeric id stays the same, so users' plants keep
  pointing at it),
- an entry removed from the JSON stays in the DB, because someone's plant may still use it.
"""

import json
from pathlib import Path

from pydantic import TypeAdapter
from sqlmodel import Session, select

from app.models import CatalogPlant
from app.schemas import CatalogSeedEntry

SEED_FILE = Path(__file__).resolve().parent.parent / "seed" / "catalog.json"


def load_catalog_seed(path: Path = SEED_FILE) -> list[CatalogSeedEntry]:
    """Read and validate the JSON. A typo in the file fails loudly here, not later in the app."""
    entries = TypeAdapter(list[CatalogSeedEntry]).validate_json(path.read_bytes())
    slugs = [entry.slug for entry in entries]
    duplicates = {slug for slug in slugs if slugs.count(slug) > 1}
    if duplicates:
        raise ValueError(f"Duplicate slugs in {path.name}: {sorted(duplicates)}")
    return entries


def seed_catalog(session: Session, entries: list[CatalogSeedEntry] | None = None) -> int:
    """Insert or update every catalog entry. Returns how many entries the file has."""
    if entries is None:
        entries = load_catalog_seed()
    existing = {row.slug: row for row in session.exec(select(CatalogPlant)).all()}

    for entry in entries:
        values = entry.model_dump()
        row = existing.get(entry.slug)
        if row is None:
            session.add(CatalogPlant(**values))
        else:
            row.sqlmodel_update(values)
            session.add(row)
    session.commit()
    return len(entries)


if __name__ == "__main__":
    # Quick check of the JSON without starting the server:  uv run python -m app.seed
    print(f"{len(load_catalog_seed())} catalog entries look valid.")
    print(json.dumps(load_catalog_seed()[0].model_dump(mode="json"), indent=2))
