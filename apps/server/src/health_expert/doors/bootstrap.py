"""Startup bootstrap for the database: bring the schema up to date.

`run_migrations` runs Alembic synchronously against the database URL. It is
called through `asyncio.to_thread` at application startup, since Alembic's
engine is the sync one (`sync_url` swaps the async driver out).
"""

from __future__ import annotations

from pathlib import Path

from alembic import command
from alembic.config import Config
from sqlalchemy.engine import make_url

from .. import ROOT
from ..config import settings

ALEMBIC_INI = ROOT / "apps" / "server" / "alembic.ini"
ALEMBIC_DIR = ROOT / "apps" / "server" / "alembic"


def sync_url(url: str) -> str:
    """The synchronous driver URL for an async SQLAlchemy URL."""
    if url.startswith("sqlite+aiosqlite://"):
        return "sqlite://" + url[len("sqlite+aiosqlite://") :]
    if url.startswith("postgresql+psycopg_async://"):
        return "postgresql+psycopg://" + url[len("postgresql+psycopg_async://") :]
    return url


def _ensure_sqlite_dir(url: str) -> None:
    parsed = make_url(url)
    if parsed.get_backend_name() == "sqlite" and parsed.database and parsed.database != ":memory:":
        Path(parsed.database).parent.mkdir(parents=True, exist_ok=True)


def run_migrations(url: str | None = None) -> None:
    """Upgrade the schema at `url` (default: the configured database) to head."""
    target = url or settings.DATABASE_URL
    sync = sync_url(target)
    _ensure_sqlite_dir(sync)
    config = Config(str(ALEMBIC_INI))
    config.set_main_option("script_location", str(ALEMBIC_DIR))
    # ConfigParser interpolation: a literal `%` (common in percent-encoded
    # passwords) must be doubled for `set_main_option` and is unescaped on read.
    config.set_main_option("sqlalchemy.url", sync.replace("%", "%%"))
    command.upgrade(config, "head")
