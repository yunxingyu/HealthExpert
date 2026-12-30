"""Startup bootstrap for the database: bring the schema up to date and seed.

`run_migrations` runs Alembic synchronously against the database URL. It is
called through `asyncio.to_thread` at application startup, since Alembic's
engine is the sync one (`sync_url` swaps the async driver out).
`ensure_admin` runs afterwards on the async session factory and creates the
first administrator only when no usable admin exists.
"""

from __future__ import annotations

import logging
import uuid
from pathlib import Path

from alembic import command
from alembic.config import Config
from sqlalchemy import select
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from .. import ROOT, database, security
from ..config import settings
from ..models.user import User
from .api.common import usable_admin_count

ALEMBIC_INI = ROOT / "apps" / "server" / "alembic.ini"
ALEMBIC_DIR = ROOT / "apps" / "server" / "alembic"

#: Deterministic id of the seeded administrator.
SEED_ADMIN_ID = uuid.UUID("00000000-0000-0000-0000-000000000001")

logger = logging.getLogger(__name__)


def sync_url(url: str) -> str:
    """The synchronous driver URL for an async SQLAlchemy URL."""
    if url.startswith("sqlite+aiosqlite://"):
        return "sqlite://" + url[len("sqlite+aiosqlite://") :]
    if url.startswith("postgresql+psycopg_async://"):
        return "postgresql+psycopg://" + url[len("postgresql+psycopg_async://") :]
    return url


def ensure_sqlite_dir(url: str) -> None:
    """Create the parent directory of a file-backed SQLite URL if missing."""
    parsed = make_url(url)
    if parsed.get_backend_name() == "sqlite" and parsed.database and parsed.database != ":memory:":
        Path(parsed.database).parent.mkdir(parents=True, exist_ok=True)


def run_migrations(url: str | None = None) -> None:
    """Upgrade the schema at `url` (default: the configured database) to head."""
    target = url or settings.DATABASE_URL
    sync = sync_url(target)
    ensure_sqlite_dir(sync)
    config = Config(str(ALEMBIC_INI))
    config.set_main_option("script_location", str(ALEMBIC_DIR))
    # ConfigParser interpolation: a literal `%` (common in percent-encoded
    # passwords) must be doubled for `set_main_option` and is unescaped on read.
    config.set_main_option("sqlalchemy.url", sync.replace("%", "%%"))
    command.upgrade(config, "head")


async def ensure_admin(
    session_factory: async_sessionmaker[AsyncSession] | None = None,
) -> bool:
    """Create the default administrator when no usable admin exists.

    Returns True when an admin was created. A taken username (soft-deleted
    accounts still hold theirs) or a password bcrypt cannot hash is logged
    and skipped rather than failing startup: the admin invariants keep a
    usable admin alive, so this only happens on a hand-edited database.
    """
    factory = session_factory or database.async_session
    async with factory() as db:
        if await usable_admin_count(db) > 0:
            return False
        taken = (
            await db.execute(
                select(User.id).where(User.username == settings.ADMIN_USERNAME)
            )
        ).first()
        if taken is not None:
            logger.error(
                "Cannot seed admin: username %r is already taken",
                settings.ADMIN_USERNAME,
            )
            return False
        try:
            password_hash = security.hash_password(settings.ADMIN_PASSWORD)
        except ValueError as error:
            logger.error("Cannot seed admin: invalid ADMIN_PASSWORD (%s)", error)
            return False
        db.add(
            User(
                id=SEED_ADMIN_ID,
                username=settings.ADMIN_USERNAME,
                email=(settings.ADMIN_EMAIL or "").strip() or None,
                password_hash=password_hash,
                role="admin",
                membership_level="premium",
                is_active=True,
            )
        )
        await db.commit()
    logger.warning(
        "Seeded default admin: username=%s password=%s — change ADMIN_PASSWORD "
        "to override the default credentials",
        settings.ADMIN_USERNAME,
        settings.ADMIN_PASSWORD,
    )
    return True
