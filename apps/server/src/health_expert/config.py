"""Server settings, read from the environment and the repository `.env`.

Defaults keep `./scripts/quickstart.sh` zero-dependency: a SQLite file under
the repository's `data/` directory. Point `DATABASE_URL` at PostgreSQL (with
the `[postgres]` extra installed) to run against a server instead.
"""

from pydantic_settings import BaseSettings, SettingsConfigDict

from . import ROOT

#: The development placeholder JWT secret; startup warns while it is in use.
DEFAULT_SECRET_KEY = "change-me-in-production"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=str(ROOT / ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    #: Default: SQLite in `<repo>/data/health_expert.db`. The directory is
    #: created at startup, not here — importing settings has no side effects.
    DATABASE_URL: str = f"sqlite+aiosqlite:///{(ROOT / 'data' / 'health_expert.db').as_posix()}"
    SECRET_KEY: str = DEFAULT_SECRET_KEY
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440
    ADMIN_USERNAME: str = "admin"
    ADMIN_PASSWORD: str = "admin123"
    ADMIN_EMAIL: str = "admin@example.com"


settings = Settings()
