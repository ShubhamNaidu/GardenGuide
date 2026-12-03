"""Garden Guide API entry point.

Run locally:   uv run fastapi dev app/main.py --host 127.0.0.1 --port 8000
Interactive docs: http://127.0.0.1:8000/docs
"""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from sqlmodel import Session

from app.auth.routes import router as auth_router
from app.db import create_db_and_tables, engine
from app.routers.analysis import router as analysis_router
from app.routers.catalog import router as catalog_router
from app.routers.chat import router as chat_router
from app.routers.me import router as me_router
from app.routers.plants import router as plants_router
from app.routers.recommend import router as recommend_router
from app.routers.tasks import router as tasks_router
from app.seed import seed_catalog


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    create_db_and_tables()
    with Session(engine) as session:
        seed_catalog(session)  # load/refresh the plant catalog from seed/catalog.json
    yield


app = FastAPI(title="Garden Guide API", version="0.4.0", lifespan=lifespan)
app.include_router(auth_router)
app.include_router(me_router)
app.include_router(catalog_router)
app.include_router(plants_router)
app.include_router(tasks_router)
app.include_router(analysis_router)
app.include_router(recommend_router)
app.include_router(chat_router)


@app.get("/health", tags=["meta"])
def health() -> dict[str, str]:
    return {"status": "ok"}
