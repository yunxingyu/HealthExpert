"""Shared fixtures: a fresh SQLite database per test, an API client, user factory."""

from __future__ import annotations

from datetime import UTC, datetime

import pytest_asyncio
from health_expert import security
from health_expert.database import Base, get_db
from health_expert.doors.guard import LOGIN_ATTEMPTS, REGISTER_LIMIT
from health_expert.doors.http import app
from health_expert.models import User
from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine


@pytest_asyncio.fixture
async def sessionmaker(tmp_path):
    """An async session factory over a freshly created SQLite file."""
    db_file = tmp_path / "test.db"
    engine = create_async_engine(f"sqlite+aiosqlite:///{db_file.as_posix()}")
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    maker = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)
    try:
        yield maker
    finally:
        await engine.dispose()


@pytest_asyncio.fixture
async def client(sessionmaker):
    """An HTTP client against the app, with `get_db` pointing at the test db."""

    async def _get_db():
        async with sessionmaker() as session:
            yield session

    app.dependency_overrides[get_db] = _get_db
    LOGIN_ATTEMPTS.reset()
    REGISTER_LIMIT.reset()
    transport = ASGITransport(app=app)
    try:
        async with AsyncClient(transport=transport, base_url="http://test") as client:
            yield client
    finally:
        app.dependency_overrides.pop(get_db, None)
        LOGIN_ATTEMPTS.reset()
        REGISTER_LIMIT.reset()


@pytest_asyncio.fixture
async def make_user(sessionmaker):
    """Factory that inserts a user with sensible defaults and returns it."""

    async def _make(
        username: str = "alice",
        password: str = "secret123",
        role: str = "user",
        membership_level: str = "free",
        is_active: bool = True,
        deleted: bool = False,
        display_name: str | None = None,
        email: str | None = None,
    ) -> User:
        user = User(
            username=username,
            password_hash=security.hash_password(password),
            role=role,
            membership_level=membership_level,
            is_active=is_active,
            deleted_at=datetime.now(UTC) if deleted else None,
            display_name=display_name,
            email=email,
        )
        async with sessionmaker() as db:
            db.add(user)
            await db.commit()
            await db.refresh(user)
        return user

    return _make
