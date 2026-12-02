"""Garden Guide API entry point.

Run locally:   uv run fastapi dev app/main.py --host 127.0.0.1 --port 8000
Interactive docs: http://127.0.0.1:8000/docs
"""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI

from app.auth.routes import router as auth_router
from app.db import create_db_and_tables
from app.routers.me import router as me_router


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    create_db_and_tables()
    yield


app = FastAPI(title="Garden Guide API", version="0.1.0", lifespan=lifespan)
app.include_router(auth_router)
app.include_router(me_router)


@app.get("/health", tags=["meta"])
def health() -> dict[str, str]:
    return {"status": "ok"}
