import uuid

import pytest
from health_expert.doors import bootstrap
from health_expert.models.user import User
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine


def _maker(tmp_path):
    db = tmp_path / "seed.db"
    url = f"sqlite+aiosqlite:///{db.as_posix()}"
    bootstrap.run_migrations(url)
    engine = create_async_engine(url)
    return engine, async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)


@pytest.mark.asyncio
async def test_seed_creates_one_premium_admin(tmp_path):
    engine, maker = _maker(tmp_path)
    try:
        assert await bootstrap.ensure_admin(maker) is True
        assert await bootstrap.ensure_admin(maker) is False
        async with maker() as db:
            admins = (await db.execute(select(User))).scalars().all()
        assert len(admins) == 1
        admin = admins[0]
        assert admin.id == uuid.UUID("00000000-0000-0000-0000-000000000001")
        assert admin.username == "admin" and admin.role == "admin"
        assert admin.membership_level == "premium"
    finally:
        await engine.dispose()


@pytest.mark.asyncio
async def test_seed_skips_when_username_taken(tmp_path, monkeypatch):
    engine, maker = _maker(tmp_path)
    try:
        async with maker() as db:
            db.add(User(username="admin", password_hash="x", role="user", membership_level="free"))
            await db.commit()
        assert await bootstrap.ensure_admin(maker) is False  # 不抛异常
        async with maker() as db:
            count = (await db.execute(select(func.count()).select_from(User).where(User.role == "admin"))).scalar_one()
        assert count == 0
    finally:
        await engine.dispose()


@pytest.mark.asyncio
async def test_seed_skips_when_username_held_by_soft_deleted_user(tmp_path):
    from datetime import UTC, datetime

    engine, maker = _maker(tmp_path)
    try:
        async with maker() as db:
            db.add(
                User(
                    username="admin",
                    password_hash="x",
                    role="user",
                    membership_level="free",
                    deleted_at=datetime.now(UTC),
                )
            )
            await db.commit()
        assert await bootstrap.ensure_admin(maker) is False
        async with maker() as db:
            count = (await db.execute(select(func.count()).select_from(User))).scalar_one()
        assert count == 1
    finally:
        await engine.dispose()


@pytest.mark.asyncio
async def test_seed_skips_unhashable_password(tmp_path, monkeypatch):
    from health_expert.config import settings

    monkeypatch.setattr(settings, "ADMIN_PASSWORD", "密" * 30)
    engine, maker = _maker(tmp_path)
    try:
        assert await bootstrap.ensure_admin(maker) is False
        async with maker() as db:
            count = (await db.execute(select(func.count()).select_from(User))).scalar_one()
        assert count == 0
    finally:
        await engine.dispose()
