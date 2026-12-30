"""Alembic environment: a sync engine over the target database.

`health_expert.doors.bootstrap.run_migrations` sets the real URL on the config
before calling `command.upgrade`. A bare `alembic` invocation leaves the
placeholder from `alembic.ini` and falls back to the application settings.
"""

from __future__ import annotations

from alembic import context
from health_expert.config import settings
from health_expert.database import Base
from health_expert.doors import bootstrap
from health_expert.models import *
from sqlalchemy import engine_from_config, pool

config = context.config

if (config.get_main_option("sqlalchemy.url") or "") in ("", "sqlite:///placeholder"):
    # `%%` escapes a literal `%` for ConfigParser interpolation on read.
    config.set_main_option(
        "sqlalchemy.url", bootstrap.sync_url(settings.DATABASE_URL).replace("%", "%%")
    )

target_metadata = Base.metadata


def run_migrations_offline() -> None:
    url = config.get_main_option("sqlalchemy.url")
    context.configure(
        url=url,
        target_metadata=target_metadata,
        literal_binds=True,
        dialect_opts={"paramstyle": "named"},
    )
    with context.begin_transaction():
        context.run_migrations()


def run_migrations_online() -> None:
    # A bare `alembic upgrade head` must work on a fresh checkout where the
    # SQLite parent directory (e.g. `data/`) does not exist yet.
    bootstrap.ensure_sqlite_dir(config.get_main_option("sqlalchemy.url") or "")
    connectable = engine_from_config(
        config.get_section(config.config_ini_section, {}),
        prefix="sqlalchemy.",
        poolclass=pool.NullPool,
    )
    with connectable.connect() as connection:
        context.configure(connection=connection, target_metadata=target_metadata)
        with context.begin_transaction():
            context.run_migrations()


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
