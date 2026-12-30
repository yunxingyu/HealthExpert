"""Async SQLAlchemy: the engine, the session factory and the ORM base.

Creating the engine at import time does not connect or create files; the
first query does, and the sqlite data directory is created at startup.
"""

from collections.abc import AsyncGenerator

from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase

from .config import settings

engine = create_async_engine(settings.DATABASE_URL)
async_session = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)


class Base(DeclarativeBase):
    """Declarative base every ORM model inherits from."""


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """Per-request session dependency for the HTTP doors."""
    async with async_session() as session:
        yield session
