import sqlite3

from health_expert.doors import bootstrap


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
