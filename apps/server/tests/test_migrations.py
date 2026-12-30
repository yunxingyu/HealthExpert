import os
import sqlite3
import subprocess
import sys
from pathlib import Path

from health_expert.doors import bootstrap

SERVER_DIR = Path(__file__).resolve().parents[1]


def test_upgrade_head_creates_users_table(tmp_path):
    db = tmp_path / "m.db"
    url = f"sqlite+aiosqlite:///{db.as_posix()}"
    bootstrap.run_migrations(url)
    bootstrap.run_migrations(url)  # 幂等
    with sqlite3.connect(db) as conn:
        cols = {row[1] for row in conn.execute("PRAGMA table_info(users)")}
    assert {
        "id", "username", "display_name", "email", "password_hash", "role",
        "membership_level", "is_active", "deleted_at", "last_login_at",
        "created_at", "updated_at",
    } <= cols


def test_upgrade_head_handles_percent_in_sqlite_path(tmp_path):
    # `%zz` is not a percent-encoding, so SQLAlchemy keeps the path literal
    # while the raw `%` still trips ConfigParser interpolation unless escaped.
    db = tmp_path / "p%zzss.db"
    url = f"sqlite+aiosqlite:///{db.as_posix()}"
    bootstrap.run_migrations(url)
    with sqlite3.connect(db) as conn:
        tables = {row[0] for row in conn.execute("SELECT name FROM sqlite_master WHERE type='table'")}
    assert "users" in tables


def test_bare_alembic_upgrade_creates_missing_sqlite_dir(tmp_path):
    # The documented manual command (`cd apps/server && alembic upgrade head`)
    # must work on a fresh checkout whose SQLite parent directory is missing.
    db = tmp_path / "fresh" / "data" / "m.db"
    env = {**os.environ, "DATABASE_URL": f"sqlite+aiosqlite:///{db.as_posix()}"}
    result = subprocess.run(
        [sys.executable, "-m", "alembic", "upgrade", "head"],
        cwd=SERVER_DIR,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert db.exists()
    with sqlite3.connect(db) as conn:
        tables = {row[0] for row in conn.execute("SELECT name FROM sqlite_master WHERE type='table'")}
    assert "users" in tables
