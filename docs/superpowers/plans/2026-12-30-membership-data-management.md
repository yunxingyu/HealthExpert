# HealthExpert 会员与数据管理系统实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 参考 mower-auto-test 的前后端架构，把 HealthExpert 升级为有 SQLite/PostgreSQL 持久化、JWT 账号体系、全端登录、会员等级（管理员设置 + 用户自选）与 Web 数据管理后台（用户管理）的应用，并为后续保健中心高级功能门控预留接口。

**Architecture:** 服务端保持 `brain/`（纯领域，新增 `membership.py`）与 `doors/`（传输层）两半；新增 `config.py`/`database.py`/`models/`/`schemas/`/`security.py` 与 `doors/api/{auth,users,common,router}.py`、`doors/deps.py`、`doors/bootstrap.py`。Web 引入 react-router-dom + Zustand + axios，新增 `/login` 与 `/admin`，沿用 `he-*` 风格；Flutter 补登录页与会员等级自选。协议（A2UI）与 catalog/prompts 不动。

**Tech Stack:** FastAPI + SQLAlchemy 2.0 async + Alembic + aiosqlite（`DATABASE_URL` 可切 `postgresql+psycopg://`）+ bcrypt + PyJWT + pydantic-settings；React 19 + Vite 8 + react-router-dom 7 + Zustand 5 + axios；Flutter 3.52（现有 a2ui 客户端）。

**Spec:** `docs/superpowers/specs/2026-12-30-membership-data-management-design.md`

## Global Constraints

- 生成文件不手改：`skills/`、`renderers/flutter/assets/catalog.json` 不动；不改 `catalogs/`、`prompts/`。
- `brain/` 不导入 `doors/`/`database`/`models`；门面导入 brain，绝不反向。
- 默认数据库 `sqlite+aiosqlite:///<仓库根>/data/health_expert.db`；`data/` 加入 `.gitignore`；启动时自动迁移 + 种子管理员，`./scripts/quickstart.sh` 仍一键零依赖。
- 管理员种子：`ADMIN_USERNAME=admin`、`ADMIN_PASSWORD=admin123`、`ADMIN_EMAIL=admin@example.com`、固定 UUID `00000000-0000-0000-0000-000000000001`，`role="admin"`、`membership_level="premium"`。
- 会员等级固定三档：`free` 普通会员 rank 0（基础健康记录与对话）、`plus` 高级会员 rank 1（进阶健康分析与个性化建议）、`premium` 尊享会员 rank 2（保健中心全部高级功能）；`DEFAULT_LEVEL="free"`。
- 「可用管理员」= `role=="admin" and is_active and deleted_at is None`；不能自我降级/禁用/删除，也不能令可用管理员归零。
- 登录错误 detail 沿用 mower 英文文案：`Invalid credentials`(401)、`Account deleted`(403)、`Account disabled`(403)；登录限流：同一用户名 5 分钟 10 次失败，超限 429。
- Web localStorage 键：`health-expert:token`、`health-expert:user`、`health-expert:key:<userId>`（DeepSeek Key 按账号隔离，旧全局 `health-expert:key` 不再读取）。
- 任意带 token 的请求收到 401 → 清登录态并跳 `/login`（Web）；Flutter `chat()` 401 → `AuthExpiredEvent` → 回登录页。Flutter 启动 `fetchMe` 仅 401/403 清 token，网络错误保留 token 并显示连接失败页。
- 所有 commit 末尾附 `Co-Authored-By: Claude Code <noreply@anthropic.com>`；不要提交 `.idea/workspace.xml`。分支：`git checkout -b feat/membership-data-management`（保留现有未提交的 `apps/web/src/components/BrandMark.tsx`，它被 `App.tsx` 导入，需在 Task 7 一并提交）。
- 测试命令（从仓库根）：服务端 `.venv/Scripts/python.exe -m pytest apps/server/tests/test_x.py -q`；Web `npx vitest run apps/web/test/x.test.ts` 或 `npm test`；类型 `npm run typecheck`；构建 `npm run build`；Flutter `bash scripts/flutter.sh`；lint `.venv/Scripts/python.exe -m ruff check apps/server scripts`。

## Review Focus

1. 未知/非法会员等级必须 fail-closed：`at_least` 返回 false、API 422、前端 `atLeast` 返回 false（Task 1/3/4/6 测试）。
2. 多字节密码按**字节**判 72 上限（中文 30 字 = 90 字节应 400），用户名空白/重复（Task 3/4 测试）。
3. 用户被禁用/软删除或 token 被篡改后，旧 token 立刻 401；登录错误不泄露账号状态（Task 2/3 测试）。
4. 管理员自锁与「最后一个管理员」：自我降级/禁用/删除 400；种子用户名被占用时不崩启动（Task 4 测试）。
5. 跨账号隔离：DeepSeek Key 存储名按 userId 区分；会话归属用户（Task 5/6 测试）。
6. 401 中途过期：Web fetch(SSE) 与 axios 都登出；Flutter `AuthExpiredEvent` 触发回调（Task 6/10 测试，Web SSE 手动冒烟）。

---

### Task 1: 服务端基础 — 依赖、配置、数据库、会员领域

**Files:**
- Modify: `apps/server/pyproject.toml`
- Create: `apps/server/src/health_expert/config.py`
- Create: `apps/server/src/health_expert/database.py`
- Create: `apps/server/src/health_expert/brain/membership.py`
- Test: `apps/server/tests/test_membership.py`

**Interfaces:**
- Produces:
  - `config.Settings`（pydantic-settings `BaseSettings`，`env_file=ROOT/".env"`，`extra="ignore"`）字段：`DATABASE_URL: str`、`SECRET_KEY: str`、`ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440`、`ADMIN_USERNAME: str = "admin"`、`ADMIN_PASSWORD: str = "admin123"`、`ADMIN_EMAIL: str = "admin@example.com"`；模块级 `settings = Settings()`。默认 `DATABASE_URL = f"sqlite+aiosqlite:///{(ROOT / 'data' / 'health_expert.db').as_posix()}"`。
  - `database.engine`、`database.async_session`（`async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)`）、`database.Base(DeclarativeBase)`、`async def get_db() -> AsyncGenerator[AsyncSession, None]`。引擎在 import 时创建，但不连接、不建目录。
  - `brain.membership`: `Level(code,label,rank,description)` dataclass；`LEVELS: tuple[Level, ...]`、`DEFAULT_LEVEL = "free"`、`is_level(code: str) -> bool`、`level(code: str) -> Level | None`、`rank_of(code: str) -> int`（未知返回 `-1`）、`at_least(level_code: str, required: str) -> bool`、`describe_levels() -> list[dict[str, Any]]`。

- [ ] **Step 0: 建分支**

```bash
git checkout -b feat/membership-data-management
```

- [ ] **Step 1: 加依赖并安装**

`apps/server/pyproject.toml` 的 `[project].dependencies` 追加：
`"sqlalchemy[asyncio]>=2.0.40,<3"`、`"aiosqlite>=0.20,<1"`、`"alembic>=1.15,<2"`、`"pydantic-settings>=2.9,<3"`、`"bcrypt>=4.0,<6"`、`"PyJWT>=2.10,<3"`；
新增 `[project.optional-dependencies]` 的 `postgres = ["psycopg[binary]>=3.2,<4"]`（保留 `dev`）。
运行：`.venv/Scripts/python.exe -m pip install -e "apps/server[dev]"`。

- [ ] **Step 2: 写失败测试 `apps/server/tests/test_membership.py`**

```python
from health_expert.brain import membership


def test_levels_are_ordered_and_described():
    assert [l.code for l in membership.LEVELS] == ["free", "plus", "premium"]
    assert [l.rank for l in membership.LEVELS] == [0, 1, 2]
    assert membership.DEFAULT_LEVEL == "free"
    assert membership.describe_levels() == [
        {"code": "free", "label": "普通会员", "rank": 0, "description": "基础健康记录与对话"},
        {"code": "plus", "label": "高级会员", "rank": 1, "description": "进阶健康分析与个性化建议"},
        {"code": "premium", "label": "尊享会员", "rank": 2, "description": "保健中心全部高级功能"},
    ]


def test_at_least_compares_ranks_and_rejects_unknown():
    assert membership.at_least("premium", "plus")
    assert membership.at_least("plus", "plus")
    assert not membership.at_least("free", "plus")
    assert not membership.at_least("vip", "free")
    assert not membership.at_least("free", "vip")
    assert membership.level("plus").label == "高级会员"
    assert membership.level("nope") is None
    assert membership.rank_of("nope") == -1
```

- [ ] **Step 3: 运行确认失败**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_membership.py -q`
Expected: FAIL（ModuleNotFoundError: health_expert.brain.membership）。

- [ ] **Step 4: 实现 `config.py`、`database.py`、`brain/membership.py`**

- `config.py`：`from . import ROOT`，按 Interfaces 定义 `Settings` + `settings`；`model_config = SettingsConfigDict(env_file=str(ROOT / ".env"), env_file_encoding="utf-8", extra="ignore")`。
- `database.py`：按 Interfaces 定义；不在此处 mkdir。
- `brain/membership.py`：按 Interfaces 定义；`at_least` 对未知等级返回 `False`（`is_level` 检查）。

- [ ] **Step 5: 运行确认通过，并验证配置/数据库可导入**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_membership.py -q`
Expected: PASS（3 passed）。
Run: `.venv/Scripts/python.exe -c "from health_expert.config import settings; from health_expert.database import Base, get_db; print(settings.DATABASE_URL)"`
Expected: 打印 sqlite URL，无异常。

- [ ] **Step 6: Commit**

```bash
git add apps/server/pyproject.toml apps/server/src/health_expert/config.py apps/server/src/health_expert/database.py apps/server/src/health_expert/brain/membership.py apps/server/tests/test_membership.py
git commit -m "feat(server): add settings, database and membership domain"
```

---

### Task 2: User 模型、Schemas、密码/JWT 安全、Alembic 迁移与测试夹具

**Files:**
- Create: `apps/server/src/health_expert/models/__init__.py`
- Create: `apps/server/src/health_expert/models/user.py`
- Create: `apps/server/src/health_expert/schemas/__init__.py`
- Create: `apps/server/src/health_expert/schemas/user.py`
- Create: `apps/server/src/health_expert/security.py`
- Create: `apps/server/src/health_expert/doors/__init__.py`（若已存在则跳过）
- Create: `apps/server/src/health_expert/doors/bootstrap.py`（仅 `run_migrations`）
- Create: `apps/server/alembic.ini`、`apps/server/alembic/env.py`、`apps/server/alembic/versions/0001_create_users.py`
- Create: `apps/server/tests/conftest.py`
- Test: `apps/server/tests/test_security.py`、`apps/server/tests/test_migrations.py`

**Interfaces:**
- Consumes: Task 1 的 `settings`, `Base`, `async_session`, `membership`。
- Produces:
  - `models.user.User`（表 `users`）：`id: uuid.UUID`（`Uuid`, pk, default uuid4）、`username` String(100) unique、`display_name` String(100) nullable、`email` String(255) nullable、`password_hash` String(255)、`role` String(20) default `"user"`、`membership_level` String(20) default `"free"`、`is_active` Boolean default True、`deleted_at` / `last_login_at` DateTime(timezone=True) nullable、`created_at` / `updated_at` DateTime(timezone=True) `server_default=func.now()`（updated_at 带 `onupdate=func.now()`）。
  - `models/__init__.py`: `from .user import User; __all__ = ["User"]`。
  - `schemas/user.py`: `Role = Literal["admin", "user"]`；`RegisterRequest(username: str = Field(min_length=1, max_length=100), password: str, display_name: str | None = None)`；`UserLogin(username: str, password: str)`；`MembershipUpdate(membership_level: str)`（validator: `membership.is_level` 否则 ValueError）；`UserCreate(username, password, display_name=None, email=None, role: Role = "user", membership_level: str = DEFAULT_LEVEL, is_active: bool = True)`（membership_level 同样 validator）；`UserUpdate`（全部可选：display_name、email、password、role、membership_level、is_active；membership_level 非 None 时 validator）；`UserResponse`（`from_attributes=True`；id、username、display_name、email、role、membership_level、is_active、created_at、last_login_at）；`TokenResponse(access_token: str, token_type: str = "bearer", user: UserResponse)`。
  - `security.py`: `hash_password(password: str) -> str`（bcrypt；>72 字节抛 `ValueError("密码过长（最多 72 字节）")`）、`verify_password(password: str, password_hash: str) -> bool`（>72 字节或异常返回 False）、`create_access_token(user_id: str) -> str`（PyJWT HS256，`{"sub": user_id, "exp": now + ACCESS_TOKEN_EXPIRE_MINUTES}`）、`decode_access_token(token: str) -> str | None`（无效/过期返回 None）。
  - `doors/bootstrap.py`: `sync_url(url: str) -> str`（`sqlite+aiosqlite://`→`sqlite://`，`postgresql+psycopg_async://`→`postgresql+psycopg://`）；`run_migrations(url: str | None = None) -> None`（用 `settings.DATABASE_URL` 缺省；sqlite 先建父目录；`alembic.Config(str(ROOT/"apps"/"server"/"alembic.ini"))`，设 `script_location` 绝对路径与 `sqlalchemy.url=sync_url(target)`，`command.upgrade(config, "head")`）。
  - `tests/conftest.py` 夹具：`sessionmaker`（tmp_path sqlite 文件 + `Base.metadata.create_all`）、`client`（覆盖 `app.dependency_overrides[get_db]`，`httpx.AsyncClient(transport=ASGITransport(app=app), base_url="http://test")`，每次前后 `LOGIN_ATTEMPTS.reset()`）、`make_user`（异步工厂：`username="alice", password="secret123", role="user", membership_level="free", is_active=True, deleted=False` → 返回 `User`）。

- [ ] **Step 1: 写失败测试**

`apps/server/tests/test_security.py`：

```python
import pytest
from health_expert import security


def test_hash_and_verify_round_trip():
    h = security.hash_password("secret123")
    assert h != "secret123"
    assert security.verify_password("secret123", h)
    assert not security.verify_password("wrong", h)


def test_password_over_72_bytes_is_rejected():
    with pytest.raises(ValueError):
        security.hash_password("x" * 73)
    assert not security.verify_password("密" * 30, security.hash_password("ok123456"))


def test_token_round_trip_and_tamper():
    token = security.create_access_token("user-1")
    assert security.decode_access_token(token) == "user-1"
    assert security.decode_access_token(token + "x") is None
    assert security.decode_access_token("not-a-token") is None
```

`apps/server/tests/test_migrations.py`：

```python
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
```

- [ ] **Step 2: 运行确认失败**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_security.py apps/server/tests/test_migrations.py -q`
Expected: FAIL（模块不存在）。

- [ ] **Step 3: 实现模型、schemas、security、alembic、bootstrap、conftest**

- `models/user.py` 按 Interfaces；`doors/bootstrap.py` 的 `run_migrations` 按 Interfaces（`alembic_ini = ROOT / "apps" / "server" / "alembic.ini"`；在 `Config` 上 `set_main_option("script_location", str(ROOT / "apps" / "server" / "alembic"))`）。
- `alembic.ini`：仅 `[alembic]` 段：`script_location = alembic`、`prepend_sys_path = src`、`sqlalchemy.url = sqlite:///placeholder`。
- `alembic/env.py`：同步 `engine_from_config(config.get_section(config.config_ini_section, {}), prefix="sqlalchemy.", poolclass=pool.NullPool)`；`from health_expert.config import settings`、`from health_expert.database import Base`、`from health_expert.models import *  # noqa`；`config.set_main_option("sqlalchemy.url", bootstrap.sync_url(settings.DATABASE_URL))`；`target_metadata = Base.metadata`。
- `alembic/versions/0001_create_users.py`：`revision = "0001"`、`down_revision = None`；`op.create_table("users", ...)` 与模型列一致（`sa.Uuid()`、`sa.String(length=...)`、`sa.Boolean()`、`sa.DateTime(timezone=True)`、`server_default=sa.func.now()`、`unique=True` 在 username）；`downgrade` 删除表。
- `conftest.py` 按 Interfaces；在 fixture 里 `LOGIN_ATTEMPTS.reset()`（若 Task 3 尚未实现 `guard.LOGIN_ATTEMPTS`，先在 conftest 中仅建 sessionmaker/client/make_user，Task 3 再加 reset——两者顺序按执行任务时实际情况，保证 import 不失败）。

- [ ] **Step 4: 运行确认通过**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_security.py apps/server/tests/test_migrations.py -q`
Expected: PASS（4 passed）。
Run: `.venv/Scripts/python.exe -m pytest apps/server/tests -q`
Expected: 既有 27 个测试仍通过。

- [ ] **Step 5: Commit**

```bash
git add apps/server/src/health_expert/models apps/server/src/health_expert/schemas apps/server/src/health_expert/security.py apps/server/src/health_expert/doors/bootstrap.py apps/server/alembic.ini apps/server/alembic apps/server/tests/conftest.py apps/server/tests/test_security.py apps/server/tests/test_migrations.py
git commit -m "feat(server): add user model, schemas, JWT/bcrypt security and alembic migration"
```

---

### Task 3: 认证 API、依赖、登录限流

**Files:**
- Create: `apps/server/src/health_expert/doors/deps.py`
- Modify: `apps/server/src/health_expert/doors/guard.py`（追加 `LoginAttempts` + `LOGIN_ATTEMPTS`）
- Create: `apps/server/src/health_expert/doors/api/__init__.py`
- Create: `apps/server/src/health_expert/doors/api/common.py`
- Create: `apps/server/src/health_expert/doors/api/auth.py`
- Create: `apps/server/src/health_expert/doors/api/router.py`（先只含 auth）
- Modify: `apps/server/src/health_expert/doors/http.py`（include api_router，prefix `/api`）
- Test: `apps/server/tests/test_auth.py`

**Interfaces:**
- Consumes: Task 1/2 的 `security`, `models.User`, `schemas.user`, `brain.membership`, `get_db`, `guard`。
- Produces:
  - `doors/deps.py`: `oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/auth/login")`；`async def get_current_user(token: str = Depends(oauth2_scheme), db: AsyncSession = Depends(get_db)) -> User`（无效/过期/用户不存在/已删除/`is_active=False` → 401 `Could not validate credentials`, `WWW-Authenticate: Bearer`）；`def require_admin(user: User = Depends(get_current_user)) -> User`（非 admin → 403 `Admin access required`）；`def require_membership(required: str)` 返回依赖函数（`membership.at_least(user.membership_level, required)` 不满足 → 403 `需要{label}及以上会员等级`，未知 required 用原字符串）。
  - `guard.LoginAttempts(max_attempts: int = 10, window_seconds: float = 300.0)`：`blocked(username: str) -> bool`、`record_failure(username: str) -> None`、`clear(username: str) -> None`、`reset() -> None`；滑动时间窗按用户名计数；`LOGIN_ATTEMPTS = LoginAttempts()`。
  - `api/common.py`: `hash_user_password(password: str) -> str`（<6 字符 → 400 `密码至少需要 6 位`；>72 字节 → 400 `密码过长（最多 72 字节）`；否则 `security.hash_password`）；`async def ensure_username_unique(db, username: str, exclude_user_id: uuid.UUID | None = None) -> None`（冲突 409 `用户名 {username} 已存在`）；`def is_usable_admin(user: User) -> bool`；`async def usable_admin_count(db, exclude_id: uuid.UUID | None = None) -> int`。
  - `api/auth.py` router prefix `/auth`：
    - `POST /register`（201，`response_model=TokenResponse`）：`RegisterRequest`；username `strip()` 后为空 → 400 `用户名不能为空`；`ensure_username_unique`；创建 `role="user"`、`membership_level=membership.DEFAULT_LEVEL`、`password_hash=hash_user_password(body.password)`；`display_name` 空串归一为 `None`；commit/refresh；返回 token + user。
    - `POST /login`（`TokenResponse`）：`LOGIN_ATTEMPTS.blocked(username)` → 429 `Too many login attempts. Try again in 5 minutes.`；查用户并按 `verify_password` 校验，失败 `record_failure` + 401 `Invalid credentials`；`deleted_at is not None` → 403 `Account deleted`；`not is_active` → 403 `Account disabled`；成功 `clear`、`last_login_at = datetime.now(timezone.utc)`、commit、返回 token + user。
    - `GET /me`（`UserResponse`，Depends `get_current_user`）。
    - `PATCH /me/membership`（`UserResponse`，body `MembershipUpdate`，Depends `get_current_user` + `get_db`）：设置 `user.membership_level`，commit/refresh，返回。
  - `api/router.py`: `api_router = APIRouter(); api_router.include_router(auth_router)`。
  - `http.py`：`from .api.router import api_router` 并在 `mount_clients()` 之前 `app.include_router(api_router, prefix="/api")`。

- [ ] **Step 1: 写失败测试 `apps/server/tests/test_auth.py`**

```python
import pytest
from fastapi import HTTPException
from health_expert.doors.guard import LOGIN_ATTEMPTS


async def _bearer(client, username, password="secret123"):
    res = await client.post("/api/auth/login", json={"username": username, "password": password})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}


@pytest.mark.asyncio
async def test_register_logs_in_as_free_user(client):
    res = await client.post("/api/auth/register", json={"username": "  bob  ", "password": "secret123", "display_name": "鲍勃"})
    assert res.status_code == 201
    body = res.json()
    assert body["user"]["username"] == "bob"
    assert body["user"]["role"] == "user"
    assert body["user"]["membership_level"] == "free"
    assert body["user"]["display_name"] == "鲍勃"
    me = await client.get("/api/auth/me", headers={"Authorization": f"Bearer {body['access_token']}"})
    assert me.status_code == 200 and me.json()["username"] == "bob"


@pytest.mark.asyncio
async def test_register_rejects_duplicate_blank_and_overlong_password(client, make_user):
    await make_user(username="alice")
    dup = await client.post("/api/auth/register", json={"username": "alice", "password": "secret123"})
    assert dup.status_code == 409
    blank = await client.post("/api/auth/register", json={"username": "   ", "password": "secret123"})
    assert blank.status_code == 400
    long_pw = await client.post("/api/auth/register", json={"username": "carol", "password": "密" * 30})
    assert long_pw.status_code == 400
    short_pw = await client.post("/api/auth/register", json={"username": "dave", "password": "123"})
    assert short_pw.status_code == 400


@pytest.mark.asyncio
async def test_login_failures_and_account_states(client, make_user):
    await make_user(username="alice")
    bad = await client.post("/api/auth/login", json={"username": "alice", "password": "nope"})
    assert bad.status_code == 401 and bad.json()["detail"] == "Invalid credentials"
    await make_user(username="disabled", is_active=False)
    off = await client.post("/api/auth/login", json={"username": "disabled", "password": "secret123"})
    assert off.status_code == 403 and off.json()["detail"] == "Account disabled"
    await make_user(username="gone", deleted=True)
    deleted = await client.post("/api/auth/login", json={"username": "gone", "password": "secret123"})
    assert deleted.status_code == 403 and deleted.json()["detail"] == "Account deleted"


@pytest.mark.asyncio
async def test_login_rate_limit_blocks_after_ten_failures(client, make_user):
    await make_user(username="ratelimited", password="secret123")
    LOGIN_ATTEMPTS.reset()
    for _ in range(10):
        res = await client.post("/api/auth/login", json={"username": "ratelimited", "password": "bad"})
        assert res.status_code == 401
    blocked = await client.post("/api/auth/login", json={"username": "ratelimited", "password": "secret123"})
    assert blocked.status_code == 429
    LOGIN_ATTEMPTS.reset()


@pytest.mark.asyncio
async def test_old_token_is_rejected_after_disable(client, sessionmaker, make_user):
    user = await make_user(username="alice")
    headers = await _bearer(client, "alice")
    assert (await client.get("/api/auth/me", headers=headers)).status_code == 200
    async with sessionmaker() as db:
        from sqlalchemy import select
        from health_expert.models.user import User
        row = (await db.execute(select(User).where(User.id == user.id))).scalar_one()
        row.is_active = False
        await db.commit()
    assert (await client.get("/api/auth/me", headers=headers)).status_code == 401


@pytest.mark.asyncio
async def test_user_can_switch_own_membership_level(client, make_user):
    await make_user(username="alice")
    headers = await _bearer(client, "alice")
    res = await client.patch("/api/auth/me/membership", json={"membership_level": "premium"}, headers=headers)
    assert res.status_code == 200 and res.json()["membership_level"] == "premium"
    bad = await client.patch("/api/auth/me/membership", json={"membership_level": "vip"}, headers=headers)
    assert bad.status_code == 422


@pytest.mark.asyncio
async def test_require_membership_compares_levels():
    from types import SimpleNamespace
    from health_expert.doors.deps import require_membership

    dep = require_membership("plus")
    free = SimpleNamespace(membership_level="free")
    plus = SimpleNamespace(membership_level="plus")
    with pytest.raises(HTTPException) as err:
        await dep(user=free)
    assert err.value.status_code == 403
    assert await dep(user=plus) is plus
    with pytest.raises(HTTPException):
        await dep(user=SimpleNamespace(membership_level="vip"))
```

- [ ] **Step 2: 运行确认失败**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_auth.py -q`
Expected: FAIL（404 / import 错误）。

- [ ] **Step 3: 实现 deps、guard.LoginAttempts、api/common、api/auth、api/router、http.py include**

按 Interfaces 实现。注意 `http.py` 里 include_router 必须在 `mount_clients()` 调用之前；`guard.py` 保留既有 `RateLimit`/`SHARED_KEY_LIMIT` 不动。

- [ ] **Step 4: 运行确认通过**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_auth.py -q`
Expected: PASS（7 passed）。
Run: `.venv/Scripts/python.exe -m pytest apps/server/tests -q`
Expected: 全部通过。

- [ ] **Step 5: Commit**

```bash
git add apps/server/src/health_expert/doors/deps.py apps/server/src/health_expert/doors/guard.py apps/server/src/health_expert/doors/api apps/server/src/health_expert/doors/http.py apps/server/tests/test_auth.py
git commit -m "feat(server): add JWT auth endpoints, membership self-select and login rate limit"
```

---

### Task 4: 用户管理 API（admin）与管理员种子

**Files:**
- Create: `apps/server/src/health_expert/doors/api/users.py`
- Modify: `apps/server/src/health_expert/doors/api/router.py`（加入 users router）
- Modify: `apps/server/src/health_expert/doors/bootstrap.py`（追加 `ensure_admin`）
- Test: `apps/server/tests/test_users_api.py`、`apps/server/tests/test_admin_seed.py`

**Interfaces:**
- Consumes: Task 2/3 的 `common`, `schemas.user`, `deps.require_admin`, `models.User`, `settings`, `security`。
- Produces:
  - `api/users.py` router prefix `/users`（全部 `Depends(require_admin)`）：
    - `GET ""` → `list[UserResponse]`：`deleted_at is None`，按 `created_at` 升序。
    - `POST ""`（201）→ `UserResponse`：`UserCreate`；username strip 非空；`ensure_username_unique`；`hash_user_password`；email/display_name 空串归一 None；role、membership_level、is_active 写入；commit/refresh。
    - `PATCH "/{user_id}"` → `UserResponse`：未删除不存在 → 404 `用户不存在`；`updates = body.model_dump(exclude_unset=True)`；`password` 若出现且非空则 `password_hash = hash_user_password(...)` 并移除；`new_role = updates.get("role", user.role)`、`new_active = updates.get("is_active", user.is_active)`；自我保护：目标是自己且 `new_role != "admin"` → 400 `不能取消自己的管理员角色`；目标是自己且 `not new_active` → 400 `不能禁用当前登录账号`；若 `is_usable_admin(user)` 且（`new_role != "admin"` 或 `not new_active`）且 `await usable_admin_count(db, exclude_id=user.id) == 0` → 400 `不能禁用或降级最后一个管理员`；应用更新；commit/refresh。
    - `DELETE "/{user_id}"`（204）：`user_id == admin.id` → 400 `不能删除当前账号`；未删除不存在 → 404 `用户不存在`；若是可用管理员且 `usable_admin_count(exclude)` == 0 → 400 `不能删除最后一个管理员`；软删除 `deleted_at = now`、`is_active = False`；commit。
  - `bootstrap.ensure_admin(session_factory=None) -> bool`：默认 `database.async_session`；查可用管理员数 >0 返回 False；若 `ADMIN_USERNAME` 已被任何用户占用（含软删除）→ `logger.error(...)` 返回 False（不抛）；`security.hash_password` ValueError → 记日志返回 False；创建固定 UUID 管理员并 commit，`logger.warning` 打印用户名/密码，返回 True。

- [ ] **Step 1: 写失败测试**

`apps/server/tests/test_users_api.py`：

```python
import pytest


async def _login(client, username, password="secret123"):
    res = await client.post("/api/auth/login", json={"username": username, "password": password})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}


@pytest.mark.asyncio
async def test_only_admin_can_manage_users(client, make_user):
    await make_user(username="alice", role="user")
    headers = await _login(client, "alice")
    assert (await client.get("/api/users", headers=headers)).status_code == 403
    assert (await client.post("/api/users", json={"username": "x", "password": "secret123"}, headers=headers)).status_code == 403


@pytest.mark.asyncio
async def test_admin_creates_lists_updates_and_soft_deletes(client, make_user):
    await make_user(username="admin", role="admin", membership_level="premium")
    headers = await _login(client, "admin")
    created = await client.post(
        "/api/users",
        json={"username": "bob", "password": "secret123", "display_name": "鲍勃", "role": "user", "membership_level": "plus"},
        headers=headers,
    )
    assert created.status_code == 201
    bob = created.json()
    assert bob["membership_level"] == "plus"

    dup = await client.post("/api/users", json={"username": "bob", "password": "secret123"}, headers=headers)
    assert dup.status_code == 409

    patched = await client.patch(f"/api/users/{bob['id']}", json={"membership_level": "premium", "display_name": "小鲍"}, headers=headers)
    assert patched.status_code == 200
    assert patched.json()["membership_level"] == "premium"
    assert patched.json()["display_name"] == "小鲍"

    bad_level = await client.patch(f"/api/users/{bob['id']}", json={"membership_level": "vip"}, headers=headers)
    assert bad_level.status_code == 422

    all_users = await client.get("/api/users", headers=headers)
    assert [u["username"] for u in all_users.json()] == ["admin", "bob"]

    deleted = await client.delete(f"/api/users/{bob['id']}", headers=headers)
    assert deleted.status_code == 204
    remaining = await client.get("/api/users", headers=headers)
    assert [u["username"] for u in remaining.json()] == ["admin"]
    # 软删除后旧凭据不能登录，旧 token 也不能用
    gone = await client.post("/api/auth/login", json={"username": "bob", "password": "secret123"})
    assert gone.status_code == 403 and gone.json()["detail"] == "Account deleted"


@pytest.mark.asyncio
async def test_password_update_takes_effect(client, make_user):
    await make_user(username="admin", role="admin", membership_level="premium")
    await make_user(username="bob")
    headers = await _login(client, "admin")
    users = (await client.get("/api/users", headers=headers)).json()
    bob = next(u for u in users if u["username"] == "bob")
    res = await client.patch(f"/api/users/{bob['id']}", json={"password": "newsecret1"}, headers=headers)
    assert res.status_code == 200
    assert (await client.post("/api/auth/login", json={"username": "bob", "password": "secret123"})).status_code == 401
    assert (await client.post("/api/auth/login", json={"username": "bob", "password": "newsecret1"})).status_code == 200


@pytest.mark.asyncio
async def test_admin_cannot_lock_themselves_out(client, make_user):
    admin = await make_user(username="admin", role="admin", membership_level="premium")
    headers = await _login(client, "admin")
    for body in ({"is_active": False}, {"role": "user"}):
        res = await client.patch(f"/api/users/{admin.id}", json=body, headers=headers)
        assert res.status_code == 400
    self_delete = await client.delete(f"/api/users/{admin.id}", headers=headers)
    assert self_delete.status_code == 400
    # 还能管理其他管理员
    other = await make_user(username="admin2", role="admin", membership_level="premium")
    ok = await client.patch(f"/api/users/{other.id}", json={"is_active": False}, headers=headers)
    assert ok.status_code == 200 and ok.json()["is_active"] is False
```

`apps/server/tests/test_admin_seed.py`：

```python
import uuid

import pytest
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from health_expert.doors import bootstrap
from health_expert.models.user import User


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
```

- [ ] **Step 2: 运行确认失败**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_users_api.py apps/server/tests/test_admin_seed.py -q`
Expected: FAIL。

- [ ] **Step 3: 实现 users.py、router.py、bootstrap.ensure_admin**

按 Interfaces 实现。`users.py` 顶部 `router = APIRouter(prefix="/users", tags=["users"])`；`PATCH` 返回前 `await db.refresh(user)`。`ensure_admin` 用 `hash_password` 直接（不要 `hash_user_password`，避免 HTTPException）。

- [ ] **Step 4: 运行确认通过**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_users_api.py apps/server/tests/test_admin_seed.py -q`
Expected: PASS（4 + 2 passed）。
Run: `.venv/Scripts/python.exe -m pytest apps/server/tests -q`
Expected: 全部通过。

- [ ] **Step 5: Commit**

```bash
git add apps/server/src/health_expert/doors/api/users.py apps/server/src/health_expert/doors/api/router.py apps/server/src/health_expert/doors/bootstrap.py apps/server/tests/test_users_api.py apps/server/tests/test_admin_seed.py
git commit -m "feat(server): add admin user management API and admin seed"
```

---

### Task 5: HTTP 集成 — lifespan 迁移/种子、meta 等级、chat 与会话鉴权、会话归属

**Files:**
- Modify: `apps/server/src/health_expert/sessions.py`（`Session.user_id`、`SessionStore.peek`）
- Modify: `apps/server/src/health_expert/doors/http.py`
- Test: `apps/server/tests/test_http_auth.py`

**Interfaces:**
- Consumes: `bootstrap.run_migrations`、`bootstrap.ensure_admin`、`deps.get_current_user`、`brain.membership.describe_levels`。
- Produces:
  - `Session.user_id: str | None = None`；`SessionStore.peek(session_id: str) -> Session | None`（不存在返回 None，不创建、不更新 TTL）。
  - `http.py`：`lifespan`（`await asyncio.to_thread(bootstrap.run_migrations)` → `await bootstrap.ensure_admin()` → `yield`）挂到 `FastAPI(..., lifespan=lifespan)`；`/api/meta` 增加 `"membershipLevels": membership.describe_levels()`；`/api/chat`、`GET /api/session`、`POST /api/session/reset` 依赖 `get_current_user`。
  - 会话归属：`/api/chat` 中 `session = sessions.get(session_id)`；`session.user_id is None` 时设 `str(user.id)`，否则不等 → 403 `This session belongs to another user`。`GET /api/session`：`session = sessions.peek(session_id)`；None → `{"health": {}, "turns": 0}`；`session.user_id not in (None, str(user.id))` → 403；否则返回 health/turns。`/api/session/reset`：peek + 归属校验（403），通过则 `sessions.reset`。

- [ ] **Step 1: 写失败测试 `apps/server/tests/test_http_auth.py`**

```python
import uuid

import pytest


async def _login(client, username, password="secret123"):
    res = await client.post("/api/auth/login", json={"username": username, "password": password})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}


@pytest.mark.asyncio
async def test_meta_lists_membership_levels_publicly(client):
    res = await client.get("/api/meta")
    assert res.status_code == 200
    assert [l["code"] for l in res.json()["membershipLevels"]] == ["free", "plus", "premium"]


@pytest.mark.asyncio
async def test_chat_and_session_require_token(client, make_user):
    await make_user(username="alice")
    sid = f"s-{uuid.uuid4().hex[:8]}"
    assert (await client.post("/api/chat", json={"sessionId": sid, "apiKey": "scripted", "message": "hi"})).status_code == 401
    assert (await client.get(f"/api/session?sessionId={sid}")).status_code == 401
    assert (await client.post("/api/session/reset", json={"sessionId": sid})).status_code == 401


@pytest.mark.asyncio
async def test_authenticated_chat_runs_and_session_is_owned(client, make_user):
    await make_user(username="alice")
    await make_user(username="bob")
    alice = await _login(client, "alice")
    bob = await _login(client, "bob")
    sid = f"s-{uuid.uuid4().hex[:8]}"
    res = await client.post(
        "/api/chat",
        json={"sessionId": sid, "apiKey": "scripted", "message": "我今天走了 8432 步"},
        headers=alice,
    )
    assert res.status_code == 200
    assert "data:" in res.text
    session = await client.get(f"/api/session?sessionId={sid}", headers=alice)
    assert session.status_code == 200
    assert session.json()["health"]["steps"] == 8432
    # 别人的会话拒绝访问、拒绝续聊、拒绝重置
    assert (await client.get(f"/api/session?sessionId={sid}", headers=bob)).status_code == 403
    assert (await client.post("/api/chat", json={"sessionId": sid, "apiKey": "scripted", "message": "hi"}, headers=bob)).status_code == 403
    assert (await client.post("/api/session/reset", json={"sessionId": sid}, headers=bob)).status_code == 403
    assert (await client.post("/api/session/reset", json={"sessionId": sid}, headers=alice)).status_code == 200
```

- [ ] **Step 2: 运行确认失败**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_http_auth.py -q`
Expected: FAIL（meta 无 membershipLevels、chat 不鉴权等）。

- [ ] **Step 3: 实现 sessions.py 与 http.py 改动**

- `http.py` 顶部加 `import asyncio`、`from contextlib import asynccontextmanager`、`from fastapi import Depends`；`from ..brain import membership`；`from ..models.user import User`；`from . import bootstrap`；`from .api.router import api_router`；`from .deps import get_current_user`。
- `lifespan` + `FastAPI(..., lifespan=lifespan)`；`app.include_router(api_router, prefix="/api")`（Task 3 已加则保留）。
- `meta()` 返回 dict 增加 membershipLevels。
- 三个端点按 Interfaces 加 `user: User = Depends(get_current_user)` 与归属校验；保留既有行为。

- [ ] **Step 4: 运行确认通过**

Run: `.venv/Scripts/python.exe -m pytest apps/server/tests/test_http_auth.py -q`
Expected: PASS（3 passed）。
Run: `.venv/Scripts/python.exe -m pytest apps/server/tests -q`
Expected: 全部通过。
Run: `.venv/Scripts/python.exe -m ruff check apps/server/src apps/server/tests`
Expected: 无错误（如仅新文件有 lint 问题则修掉）。

- [ ] **Step 5: Commit**

```bash
git add apps/server/src/health_expert/sessions.py apps/server/src/health_expert/doors/http.py apps/server/tests/test_http_auth.py
git commit -m "feat(server): wire auth into chat/session endpoints and expose membership levels in meta"
```

---

### Task 6: Web 基础 — 依赖、类型、axios 客户端、authStore、会员工具、API 层

**Files:**
- Modify: `apps/web/package.json`（依赖加 `react-router-dom`、`zustand`、`axios`）
- Create: `apps/web/src/types.ts`
- Create: `apps/web/src/utils/storage.ts`
- Create: `apps/web/src/utils/membership.ts`
- Create: `apps/web/src/api/client.ts`
- Create: `apps/web/src/stores/authStore.ts`
- Modify: `apps/web/src/api.ts`
- Test: `apps/web/test/membership.test.ts`、`apps/web/test/authStore.test.ts`、`apps/web/test/storage.test.ts`

**Interfaces:**
- Produces:
  - `types.ts`: `MembershipLevel {code: string; label: string; rank: number; description: string}`；`User {id: string; username: string; display_name?: string | null; email?: string | null; role: 'admin' | 'user'; membership_level: string; is_active: boolean; created_at: string; last_login_at?: string | null}`；`UserCreate {username; password; display_name?; email?; role?: 'admin'|'user'; membership_level?: string; is_active?: boolean}`；`UserUpdate {display_name?: string|null; email?: string|null; password?: string; role?: 'admin'|'user'; membership_level?: string; is_active?: boolean}`；`AuthResponse {access_token: string; token_type: string; user: User}`。
  - `utils/storage.ts`: `TOKEN_KEY = 'health-expert:token'`、`USER_KEY = 'health-expert:user'`、`deepseekKeyStorageName(userId: string): string`（`health-expert:key:${userId}`）。
  - `utils/membership.ts`: `levelRank(code: string, levels: MembershipLevel[]): number`（找不到 -1）、`atLeast(current: string | null | undefined, required: string, levels: MembershipLevel[]): boolean`（两者都在且 rank ≥ required 才 true）、`levelLabel(code: string | null | undefined, levels: MembershipLevel[]): string`。
  - `api/client.ts`: 默认导出 axios 实例（`baseURL: '/api'`, `timeout: 15000`）；请求拦截器从 localStorage 读 `TOKEN_KEY` 加 `Authorization: Bearer`；响应拦截器 401 且 url 不含 `/auth/login`、`/auth/register` 时 `useAuthStore.getState().logout()` 并跳 `/login`（当前不在 `/login` 时 `window.location.assign('/login')`）。
  - `stores/authStore.ts`: 导出 `useAuthStore`（zustand）：状态 `token: string | null`、`user: User | null`（初始从 localStorage 读取，user JSON 解析失败为 null）；`setAuth(token, user)`（写两个键 + set）、`setUser(user)`（写 USER_KEY + set）、`logout()`（删两个键 + set null）。
  - `api.ts`：`Meta` 增加 `membershipLevels: MembershipLevel[]`；导出 `login(username, password): Promise<AuthResponse>`、`register(body: {username: string; password: string; display_name?: string}): Promise<AuthResponse>`、`loadMe(): Promise<User>`、`updateMyMembership(level: string): Promise<User>`、`listUsers(): Promise<User[]>`、`createUser(body: UserCreate): Promise<User>`、`updateUser(id: string, body: UserUpdate): Promise<User>`、`deleteUser(id: string): Promise<void>`（均走 axios `client`，返回 `response.data`）；`authorizedFetch(input, init?)` 加 Bearer 并在 401 时登出+跳 `/login`，`chat`/`loadSession`/`resetSession` 改用它（其余签名不变）。

- [ ] **Step 1: 改依赖并安装**

`apps/web/package.json` dependencies 加 `"react-router-dom": "^7.6.0"`, `"zustand": "^5.0.5"`, `"axios": "^1.9.0"`；运行 `npm install --no-fund --no-audit`。

- [ ] **Step 2: 写失败测试**

`apps/web/test/membership.test.ts`：

```ts
import {describe, expect, it} from 'vitest';
import {atLeast, levelLabel} from '../src/utils/membership.js';
import type {MembershipLevel} from '../src/types.js';

const LEVELS: MembershipLevel[] = [
  {code: 'free', label: '普通会员', rank: 0, description: ''},
  {code: 'plus', label: '高级会员', rank: 1, description: ''},
  {code: 'premium', label: '尊享会员', rank: 2, description: ''},
];

describe('membership helpers', () => {
  it('compares ranks', () => {
    expect(atLeast('premium', 'plus', LEVELS)).toBe(true);
    expect(atLeast('plus', 'plus', LEVELS)).toBe(true);
    expect(atLeast('free', 'plus', LEVELS)).toBe(false);
  });
  it('fails closed for unknown or missing levels', () => {
    expect(atLeast('vip', 'free', LEVELS)).toBe(false);
    expect(atLeast('free', 'vip', LEVELS)).toBe(false);
    expect(atLeast(null, 'free', LEVELS)).toBe(false);
  });
  it('labels levels and falls back to the raw code', () => {
    expect(levelLabel('plus', LEVELS)).toBe('高级会员');
    expect(levelLabel('unknown', LEVELS)).toBe('unknown');
    expect(levelLabel(undefined, LEVELS)).toBe('');
  });
});
```

`apps/web/test/storage.test.ts`：

```ts
import {describe, expect, it} from 'vitest';
import {TOKEN_KEY, USER_KEY, deepseekKeyStorageName} from '../src/utils/storage.js';

describe('storage keys', () => {
  it('isolates the DeepSeek key per user', () => {
    expect(TOKEN_KEY).toBe('health-expert:token');
    expect(USER_KEY).toBe('health-expert:user');
    expect(deepseekKeyStorageName('a')).toBe('health-expert:key:a');
    expect(deepseekKeyStorageName('a')).not.toBe(deepseekKeyStorageName('b'));
  });
});
```

`apps/web/test/authStore.test.ts`：

```ts
// @vitest-environment happy-dom
import {beforeEach, describe, expect, it} from 'vitest';
import {useAuthStore} from '../src/stores/authStore.js';
import {TOKEN_KEY, USER_KEY} from '../src/utils/storage.js';
import type {User} from '../src/types.js';

const USER: User = {
  id: 'u1', username: 'alice', display_name: '小艾', email: null,
  role: 'user', membership_level: 'free', is_active: true,
  created_at: '2026-12-30T00:00:00Z', last_login_at: null,
};

describe('auth store', () => {
  beforeEach(() => {
    localStorage.clear();
    useAuthStore.getState().logout();
  });
  it('setAuth persists token and user', () => {
    useAuthStore.getState().setAuth('tok', USER);
    expect(localStorage.getItem(TOKEN_KEY)).toBe('tok');
    expect(JSON.parse(localStorage.getItem(USER_KEY)!).username).toBe('alice');
    expect(useAuthStore.getState().token).toBe('tok');
  });
  it('setUser updates membership and persists', () => {
    useAuthStore.getState().setAuth('tok', USER);
    useAuthStore.getState().setUser({...USER, membership_level: 'premium'});
    expect(useAuthStore.getState().user?.membership_level).toBe('premium');
    expect(JSON.parse(localStorage.getItem(USER_KEY)!).membership_level).toBe('premium');
  });
  it('logout clears state and storage', () => {
    useAuthStore.getState().setAuth('tok', USER);
    useAuthStore.getState().logout();
    expect(useAuthStore.getState().token).toBeNull();
    expect(useAuthStore.getState().user).toBeNull();
    expect(localStorage.getItem(TOKEN_KEY)).toBeNull();
  });
});
```

- [ ] **Step 3: 运行确认失败**

Run: `npx vitest run apps/web/test/membership.test.ts apps/web/test/storage.test.ts apps/web/test/authStore.test.ts`
Expected: FAIL（模块不存在 / 依赖未装）。

- [ ] **Step 4: 实现 types.ts、utils/storage.ts、utils/membership.ts、api/client.ts、stores/authStore.ts、api.ts 改动**

按 Interfaces 实现。`api.ts` 顶部 `import client from './api/client.js'`、`import {useAuthStore} from './stores/authStore.js'`、`import {TOKEN_KEY} from './utils/storage.js'`、类型从 `./types.js` 导入并 `export type {...}` 保持现有导出；`authorizedFetch` 在 `response.status === 401` 时执行 `useAuthStore.getState().logout(); if (window.location.pathname !== '/login') window.location.assign('/login');` 后原样返回 response（让调用方走既有非 ok 分支）。`client.ts` 的拦截器不得对登录/注册 401 触发登出。

- [ ] **Step 5: 运行确认通过 + 类型检查**

Run: `npx vitest run apps/web/test/membership.test.ts apps/web/test/storage.test.ts apps/web/test/authStore.test.ts`
Expected: PASS。
Run: `npm run typecheck`
Expected: 无错误。

- [ ] **Step 6: Commit**

```bash
git add apps/web/package.json package-lock.json apps/web/src/types.ts apps/web/src/utils/storage.ts apps/web/src/utils/membership.ts apps/web/src/api/client.ts apps/web/src/stores/authStore.ts apps/web/src/api.ts apps/web/test/membership.test.ts apps/web/test/storage.test.ts apps/web/test/authStore.test.ts
git commit -m "feat(web): add auth store, axios client, membership helpers and API layer"
```

---

### Task 7: Web 路由与登录 — App 拆分、AppShell、AuthGuard、LoginPage

**Files:**
- Modify: `apps/web/src/App.tsx`
- Create: `apps/web/src/components/AppShell.tsx`
- Create: `apps/web/src/components/AuthGuard.tsx`
- Create: `apps/web/src/pages/LoginPage.tsx`
- Modify: `apps/web/src/styles.css`
- Add: `apps/web/src/components/BrandMark.tsx`（已存在未跟踪，纳入提交）

**Interfaces:**
- Consumes: Task 6 的 `useAuthStore`, `loadMe`, `login`, `register`, `deepseekKeyStorageName`, `types`。
- Produces:
  - `App.tsx`：仍负责 `loadMeta()`（加载态复用现有 `he-loading` 界面）、theme 逻辑（`document.documentElement.dataset.theme` + localStorage `health-expert:theme`）、`BrowserRouter` 路由：
    - `/login` → `<LoginPage meta={meta} />`
    - `<Route element={<AuthGuard />}>`：`/` → `<AppShell meta={meta} view="chat" />`；`/catalog` → `<AppShell meta={meta} view="catalog" />`；`/admin` → `<AppShell meta={meta} view="admin" />`
    - `*` → `<Navigate to="/" replace />`
  - `AuthGuard.tsx`：`token` 为空 → `<Navigate to="/login" replace />`；`location.pathname.startsWith('/admin')` 且 `user?.role !== 'admin'` → `<Navigate to="/" replace />`；否则 `<Outlet />`。
  - `LoginPage.tsx`（props `{meta: Meta}`）：已登录（token 存在）→ `<Navigate to="/" replace />`；登录/注册切换（useState mode）；字段用户名、密码、注册时昵称；提交 `login(username, password)` 或 `register({username, password, display_name})` → `setAuth(res.access_token, res.user)` → `navigate('/', {replace: true})`；错误映射：401 → `用户名或密码错误`；403 detail `Account disabled` → `账号已被禁用，请联系管理员`；`Account deleted` → `账号已被删除`；429 → `登录失败次数过多，请稍后再试`；409 → `用户名已存在`；其他 detail 原样显示；无响应 `无法连接服务器，请稍后重试`。包含现有 BrandMark 与 he-* 玻璃风格。
  - `AppShell.tsx`（props `{meta: Meta; view: 'chat' | 'catalog' | 'admin'}`）：保留现有 header（品牌、导航 tabs 改为 `Link` 到 `/`、`/catalog`，admin 额外显示 `/admin` 的「数据管理」、模型/主题/Key 按钮）；`view==='chat'` 显示 KeyGate 或 `<Chat>`，`catalog` 显示 `<CatalogView>`，`admin` 显示占位（Task 9 接 `AdminPage`）；模型状态 `useState(meta.defaultModel)`；DeepSeek Key 按账号隔离：
    - `apiKey` 初始值 `user ? localStorage.getItem(deepseekKeyStorageName(user.id)) ?? '' : ''`；`useEffect` 在 `user?.id` 变化时重读；
    - `keepKey(key)` 写入/删除 `deepseekKeyStorageName(user.id)`（`health-expert:key:<userId>`）；
    - 挂载时若 token 存在调用 `loadMe().then(setUser).catch(() => {})`；
    - 临时用户区（Task 8 替换为 `UserMenu`）：显示 username + 「退出登录」按钮（`logout()` + `navigate('/login')`）。
  - 样式：`styles.css` 追加 `.he-auth-*`（登录页）、`.he-user-chip` 等；配色/圆角/阴影沿用现有 `he-gate`、`he-header` 的写法。

- [ ] **Step 1: 实现路由、守卫与登录页**

按 Interfaces 实现；`App.tsx` 不再直接持有 `apiKey`、`view` 状态（移到 AppShell/路由）。移除旧的无路由 `view` state 和 `KeyGate` 分支（迁入 AppShell）。

- [ ] **Step 2: 验证类型、构建与既有测试**

Run: `npm run typecheck`
Expected: 无错误。
Run: `npm test --silent`
Expected: 既有 + Task 6 测试通过。
Run: `npm run build`
Expected: 构建成功（`apps/web/dist` 生成）。

- [ ] **Step 3: Commit**

```bash
git add apps/web/src/App.tsx apps/web/src/components/AppShell.tsx apps/web/src/components/AuthGuard.tsx apps/web/src/components/BrandMark.tsx apps/web/src/pages/LoginPage.tsx apps/web/src/styles.css
git commit -m "feat(web): add routing, auth guard, login/register page and per-user key storage"
```

---

### Task 8: Web 会员 UI — UserMenu、MembershipModal、MembershipGate

**Files:**
- Create: `apps/web/src/components/UserMenu.tsx`
- Create: `apps/web/src/components/MembershipModal.tsx`
- Create: `apps/web/src/components/MembershipGate.tsx`
- Modify: `apps/web/src/components/AppShell.tsx`（用 `UserMenu` 替换临时用户区）
- Modify: `apps/web/src/styles.css`

**Interfaces:**
- Consumes: `useAuthStore`, `updateMyMembership`, `atLeast`, `levelLabel`, `MembershipLevel`。
- Produces:
  - `UserMenu.tsx`（props `{levels: MembershipLevel[]}`）：读取 `user`；显示用户名 + 会员徽章（`<span className="he-member-badge" data-level={level}>{levelLabel(...)}</span>`，admin 另显「管理员」标签）；点击展开下拉菜单（本地 state），含「切换会员等级」按钮（打开 `MembershipModal`）与「退出登录」（`logout()` + `navigate('/login')`）。
  - `MembershipModal.tsx`（props `{levels: MembershipLevel[]; onClose: () => void}`）：读取 `user.membership_level`；渲染各等级选项卡片（label、description、「当前」标记，`aria-pressed`）；选中后点「确认切换」调用 `updateMyMembership(selected)`，成功 `useAuthStore.getState().setUser(updated)` 并 `onClose()`；失败显示错误文本（取 axios error detail 或 `切换失败`）；含关闭按钮。
  - `MembershipGate.tsx`（props `{required: string; levels: MembershipLevel[]; children: ReactNode; fallback?: ReactNode}`）：`atLeast(user?.membership_level, required, levels)` 为真渲染 `children`，否则渲染 `fallback ?? <div className="he-gate-locked">需要{levelLabel(required, levels)}及以上会员等级</div>`。
  - `AppShell.tsx` 用 `<UserMenu levels={meta.membershipLevels} />`。
  - 样式：`.he-user-menu`、`.he-user-menu-pop`、`.he-member-badge[data-level="free|plus|premium"]`、`.he-modal-*`、`.he-gate-locked`（浅/深色主题都用 CSS 变量或现有 `[data-theme]` 规则）。

- [ ] **Step 1: 实现三个组件并接入 AppShell**

按 Interfaces 实现。`MembershipModal` 使用固定定位遮罩 + 居中卡片（参照现有弹窗/卡片风格，无需第三方库）。

- [ ] **Step 2: 验证**

Run: `npm run typecheck && npm run build && npm test --silent`
Expected: 全部通过。

- [ ] **Step 3: Commit**

```bash
git add apps/web/src/components/UserMenu.tsx apps/web/src/components/MembershipModal.tsx apps/web/src/components/MembershipGate.tsx apps/web/src/components/AppShell.tsx apps/web/src/styles.css
git commit -m "feat(web): add user menu, membership self-select modal and membership gate"
```

---

### Task 9: Web 数据管理后台 — AdminPage、UserManagementPage、Modal

**Files:**
- Create: `apps/web/src/components/Modal.tsx`
- Create: `apps/web/src/pages/AdminPage.tsx`
- Create: `apps/web/src/pages/UserManagementPage.tsx`
- Modify: `apps/web/src/components/AppShell.tsx`（`view==='admin'` 渲染 `<AdminPage levels={meta.membershipLevels} />`）
- Modify: `apps/web/src/styles.css`

**Interfaces:**
- Consumes: `listUsers`, `createUser`, `updateUser`, `deleteUser`, `useAuthStore`（判断当前用户 id）、`MembershipLevel`、`User`、`UserCreate`、`UserUpdate`。
- Produces:
  - `Modal.tsx`（props `{title: string; onClose: () => void; children: ReactNode; footer?: ReactNode}`）：遮罩 + 卡片 + 标题 + 关闭按钮（点击遮罩/Esc 关闭可选）。
  - `AdminPage.tsx`（props `{levels: MembershipLevel[]}`）：标题「数据管理」+ `<UserManagementPage levels={levels} />`。
  - `UserManagementPage.tsx`（props `{levels: MembershipLevel[]}`）：
    - 加载 `listUsers()`；顶部统计/筛选 chips：全部 + 每个等级（数量），点击按等级过滤。
    - 表格列：用户名、昵称、角色（管理员/普通用户）、会员等级（行内 `<select>` 快捷调用 `updateUser(id, {membership_level})` 后刷新/更新行）、状态（启用/禁用）、上次登录（格式化或「从未登录」）、创建时间、操作（编辑；禁用/启用 → `updateUser(id, {is_active: !u.is_active})`；删除 → 确认后 `deleteUser(id)`）。对自己禁用/删除按钮 disabled（`u.id === currentUser?.id`）。
    - 「新建用户」打开 Modal 表单：用户名、昵称、邮箱、密码（必填）、角色（普通用户/管理员）、会员等级（下拉，含说明）、（编辑时）状态启用；编辑时用户名 disabled、密码留空不提交。提交：创建 → `createUser(body)`；编辑 → `updateUser(id, body)`（仅包含非空变化字段，密码为空不含）；成功关闭并刷新；失败显示 detail。
    - 所有错误以页面内提示条显示（不依赖 alert）。
  - 样式：`.he-admin-*`、`.he-table`、`.he-chip`、`.he-field`、`.he-button` 等（he-* 体系，浅/深色可读）。

- [ ] **Step 1: 实现 Modal、AdminPage、UserManagementPage 并接入 AppShell**

按 Interfaces 实现。

- [ ] **Step 2: 验证**

Run: `npm run typecheck && npm run build && npm test --silent`
Expected: 全部通过。

- [ ] **Step 3: Commit**

```bash
git add apps/web/src/components/Modal.tsx apps/web/src/pages/AdminPage.tsx apps/web/src/pages/UserManagementPage.tsx apps/web/src/components/AppShell.tsx apps/web/src/styles.css
git commit -m "feat(web): add data management admin page with user and membership management"
```

---

### Task 10: Flutter API 层 — 账号类型、认证请求、Bearer 头、401 事件

**Files:**
- Modify: `apps/flutter/lib/api.dart`
- Modify: `apps/flutter/test/api_test.dart`

**Interfaces:**
- Produces（`api.dart`）：
  - `class MembershipLevel {code, label, rank, description}` + `fromJson`（`const MembershipLevel({required this.code, required this.label, required this.rank, required this.description})`）；`Meta` 增加 `final List<MembershipLevel> membershipLevels`（构造默认 `this.membershipLevels = const []`，保持 `Meta` 的 const 构造兼容）。
  - `class User`：`const User({required this.id, required this.username, this.displayName, this.email, this.role = 'user', this.membershipLevel = 'free', this.isActive = true, this.lastLoginAt})` + `fromJson`；`bool get isAdmin => role == 'admin'`。
  - `class AuthResult { const AuthResult({required this.token, required this.user}); final String token; final User user; }`。
  - `class ApiException implements Exception {final int statusCode; final String message;}`（`toString` 返回 message）。
  - `Future<AuthResult> login(String username, String password, {http.Client? client})` → POST `$serverOrigin/api/auth/login`，JSON `{username, password}`，2xx 解析 `access_token` + `user`；非 2xx 解析 body `detail` 抛 `ApiException(status, detail)`。
  - `Future<AuthResult> register(String username, String password, {String? displayName, http.Client? client})` → POST `/api/auth/register`（201/200 均可接受）。
  - `Future<User> fetchMe(String token, {http.Client? client})` → GET `/api/auth/me` 带 `Authorization: Bearer $token`；非 200 抛 `ApiException`。
  - `Future<User> updateMyMembership(String token, String level, {http.Client? client})` → PATCH `/api/auth/me/membership` 带 Bearer，body `{'membership_level': level}`；非 200 抛 `ApiException`。
  - `ChatRequest` 增加 `required this.token`（`final String token`）；`chat()` 设置请求头 `Authorization: Bearer ${request.token}`；若响应 `statusCode == 401`，`yield const AuthExpiredEvent(); return;`；其余非 200 逻辑不变。
  - `class AuthExpiredEvent extends ChatEvent { const AuthExpiredEvent(); }`。

- [ ] **Step 1: 更新并新增 `apps/flutter/test/api_test.dart` 测试**

把 `req()` 改为 `const ChatRequest(sessionId: 's-1', apiKey: 'scripted', token: 't', message: 'hi')`，新增：

```dart
test('chat sends the bearer token', () async {
  String? auth;
  final client = MockClient((request) async {
    auth = request.headers['authorization'];
    return http.Response('data: {"type":"done"}\n\n', 200);
  });
  await chat(req(), client: client).toList();
  expect(auth, 'Bearer t');
});

test('chat 401 yields AuthExpiredEvent', () async {
  final client = MockClient((request) async => http.Response('{"detail":"Could not validate credentials"}', 401));
  final events = await chat(req(), client: client).toList();
  expect(events.single, isA<AuthExpiredEvent>());
});
```

再加 `login`/`register`/`fetchMe`/`updateMyMembership` 测试：MockClient 断言 method、URL path、`authorization` 头、body；返回的用户 JSON 解析出 `membershipLevel` 与 `isAdmin`；401/403 时 `expect(() => fetchMe('t', client: client), throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403)))`；`loadMeta` 测试 JSON 加入 `membershipLevels` 并断言解析出 3 个等级。

- [ ] **Step 2: 运行确认失败**

Run: `cd apps/flutter && flutter test test/api_test.dart`
Expected: 编译失败（`token` 参数/AuthExpiredEvent 不存在）。

- [ ] **Step 3: 实现 api.dart 改动**

按 Interfaces 实现；复用 `_str`/`_map` 等解析助手；`loadMeta` 解析 `membershipLevels` 列表。

- [ ] **Step 4: 运行确认通过**

Run: `cd apps/flutter && flutter test test/api_test.dart`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add apps/flutter/lib/api.dart apps/flutter/test/api_test.dart
git commit -m "feat(flutter): add auth API, bearer token on chat and auth-expired event"
```

---

### Task 11: Flutter Agent — token 传递与 401 回调

**Files:**
- Modify: `apps/flutter/lib/agent.dart`
- Modify: `apps/flutter/test/agent_test.dart`

**Interfaces:**
- `Agent` 构造函数新增 `required String token`（存 `_token`）与可选 `void Function()? onAuthExpired`；构造 `ChatRequest` 时传 `token: _token`。
- `_apply` 新增 `case AuthExpiredEvent(): onAuthExpired?.call(); reply.text = reply.text.isEmpty ? '登录已过期，请重新登录' : '${reply.text}\n登录已过期，请重新登录'; reply.answered = true;`。
- 其他事件处理不变。

- [ ] **Step 1: 更新/新增 `apps/flutter/test/agent_test.dart`**

- 所有 `Agent(...)` 构造加 `token: 't'`。
- 新增测试：`AuthExpiredEvent` 触发 `onAuthExpired` 回调且消息显示重新登录；发送的请求 `req.token == 't'`（在 `run: (req) { captured = req; ... }` 中断言）。

- [ ] **Step 2: 运行确认失败**

Run: `cd apps/flutter && flutter test test/agent_test.dart`
Expected: FAIL（token 参数不存在）。

- [ ] **Step 3: 实现 agent.dart 改动**

按 Interfaces 实现。

- [ ] **Step 4: 运行确认通过**

Run: `cd apps/flutter && flutter test test/agent_test.dart`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add apps/flutter/lib/agent.dart apps/flutter/test/agent_test.dart
git commit -m "feat(flutter): pass bearer token through agent and handle auth expiry"
```

---

### Task 12: Flutter 客户端 — 登录页、启动流程、按用户 Key、聊天页会员菜单

**Files:**
- Create: `apps/flutter/lib/ui/auth_page.dart`
- Modify: `apps/flutter/lib/main.dart`
- Modify: `apps/flutter/lib/ui/chat_page.dart`
- Modify: `apps/flutter/test/chat_page_test.dart`
- Test: `apps/flutter/test/auth_page_test.dart`

**Interfaces:**
- `AuthPage`（`ui/auth_page.dart`）：构造函数参数 `required Meta meta`、`required Future<AuthResult> Function(String username, String password) onLogin`、`required Future<AuthResult> Function(String username, String password, String? displayName) onRegister`、`required void Function(AuthResult result) onAuthenticated`。内部状态：`_registerMode`、username/password/displayName 控制器、`_busy`、`_error`；提交调用对应回调，成功 `onAuthenticated(result)`；异常映射：`ApiException` 401 → `用户名或密码错误`，403 message `Account disabled` → `账号已被禁用，请联系管理员`，`Account deleted` → `账号已被删除`，429 → `登录失败次数过多，请稍后再试`，409 → `用户名已存在`，其他显示 `e.message`；非 ApiException 显示 `无法连接服务器，请稍后重试`。视觉沿用 `key_gate_page.dart` 的渐变 + 光晕 + 卡片样式与 `HealthTheme` token；提供「登录 / 注册」切换、必填校验（空不提交）、加载态。
- `main.dart`：
  - 常量：`_tokenStorage = 'health-expert:token'`；`String _keyStorageFor(String userId) => 'health-expert:key:$userId'`。
  - 状态增加 `_token`、`_user`。`_boot()`：`loadMeta()`；读 token；非空则 `fetchMe(token)`，捕获 `ApiException` 仅当 `statusCode == 401 || 403` 时移除 token 并置空，其它异常照旧进入 `_error` 连接失败页（保留 token 不清）；之后按用户读取 `_keyStorageFor(user.id)`，若 `meta.keyProvided || key.isNotEmpty` 调用 `_open(key)`。
  - 渲染优先级：`_error` → 既有 splash；`meta == null` → 既有 splash；`_user == null || _token.isEmpty` → `AuthPage(meta, onLogin: login, onRegister: register, onAuthenticated: _onAuthenticated)`；`!meta.keyProvided && _key.isEmpty` → `KeyGatePage`；`agent/surfaces` 未就绪 → splash；否则 `ChatPage(agent, surfaces, openers, onReset: _reset, onChangeKey: _onChangeKey, user: _user!, membershipLevels: meta.membershipLevels, onChangeMembership: _changeMembership, onLogout: _logout)`。
  - `_onAuthenticated(AuthResult result)`：写 token 到 prefs；`setState(_token, _user)`；按用户读 Key，`meta.keyProvided || key.isNotEmpty` 时 `_open(key)`，否则留在 KeyGate。
  - `_open(key)`：`Agent(surfaces: ..., apiKey: key, token: _token, model: ... , onAuthExpired: () => unawaited(_onAuthExpired()))`。
  - `_onKey(key)`：写入 `_keyStorageFor(_user!.id)`；`setState(_key)`；`_open(key)`。
  - `_onChangeKey`：移除该用户 Key 的 prefs 项；清空 `_key/_surfaces/_agent`。
  - `_changeMembership(String code)`：`final updated = await updateMyMembership(_token, code); if (mounted) setState(() => _user = updated);`。
  - `_onAuthExpired()`：移除 token prefs，清空 token/user/surfaces/agent/key 内存状态 → AuthPage。
  - `_logout()`：移除 token prefs，清空 token/user/surfaces/agent/key 内存状态（不删按用户存的 DeepSeek Key）→ AuthPage。
- `chat_page.dart`：构造函数新增 `required User user`、`required List<MembershipLevel> membershipLevels`、`required Future<void> Function(String code) onChangeMembership`、`required VoidCallback onLogout`。AppBar actions 在换 Key/重新开始旁加账号入口（`PopupMenuButton<String>`，tooltip `账号`，child 为用户名/头像，菜单列出：等级选项 `level:<code>`（当前等级带 ✓）、`logout`「退出登录」）；选择等级时 `await onChangeMembership(code)` 并捕获异常用 SnackBar 显示 `$e`；选择 logout 调 `onLogout`。

- [ ] **Step 1: 写 `apps/flutter/test/auth_page_test.dart` 并更新 `chat_page_test.dart`**

`auth_page_test.dart`（关键用例）：

```dart
testWidgets('login submits credentials and reports the result', (tester) async {
  AuthResult? got;
  String? sentUser;
  await tester.pumpWidget(MaterialApp(
    theme: HealthTheme.light,
    home: AuthPage(
      meta: const Meta(name: 'HealthExpert', catalogId: 'c', defaultModel: 'deepseek-chat', keyProvided: true, openers: [], membershipLevels: []),
      onLogin: (u, p) async { sentUser = u; return AuthResult(token: 'tok', user: User(id: '1', username: u, role: 'user', membershipLevel: 'free', isActive: true)); },
      onRegister: (u, p, d) async => throw UnimplementedError(),
      onAuthenticated: (r) => got = r,
    ),
  ));
  await tester.enterText(find.byKey(const Key('auth-username')), 'alice');
  await tester.enterText(find.byKey(const Key('auth-password')), 'secret123');
  await tester.tap(find.byKey(const Key('auth-submit')));
  await tester.pumpAndSettle();
  expect(sentUser, 'alice');
  expect(got?.token, 'tok');
});
```

另加：注册切换后提交带 displayName 调用 `onRegister`；`onLogin` 抛 `ApiException(401, 'Invalid credentials')` 显示 `用户名或密码错误`；`ApiException(403, 'Account disabled')` 显示禁用文案。`chat_page_test.dart` 的 `buildApp` 给 `ChatPage` 传 `user: User(id: 'u1', username: 'alice', role: 'user', membershipLevel: 'free', isActive: true)`, `membershipLevels: [...]`, `onChangeMembership: (_) async {}`, `onLogout: () {}`；新增测试：AppBar 账号菜单显示用户名/等级，选择「退出登录」触发 `onLogout`；选择 `level:plus` 触发 `onChangeMembership('plus')`。

- [ ] **Step 2: 运行确认失败**

Run: `cd apps/flutter && flutter test test/auth_page_test.dart test/chat_page_test.dart`
Expected: FAIL（AuthPage 不存在 / ChatPage 参数缺失）。

- [ ] **Step 3: 实现 auth_page.dart、main.dart、chat_page.dart**

按 Interfaces 实现；`auth-username`/`auth-password`/`auth-display-name`/`auth-submit`/`auth-toggle` 用 `ValueKey` 标识便于测试。

- [ ] **Step 4: 运行确认通过**

Run: `cd apps/flutter && flutter analyze && flutter test`
Expected: analyze 无问题，全部测试通过。

- [ ] **Step 5: Commit**

```bash
git add apps/flutter/lib/ui/auth_page.dart apps/flutter/lib/main.dart apps/flutter/lib/ui/chat_page.dart apps/flutter/test/chat_page_test.dart apps/flutter/test/auth_page_test.dart
git commit -m "feat(flutter): add login/register page, auth-aware boot and membership menu"
```

---

### Task 13: 文档、环境示例、忽略规则

**Files:**
- Modify: `.env.example`
- Modify: `.gitignore`（加 `data/`）
- Modify: `README.md`
- Modify: `AGENTS.md`
- Modify: `docs/architecture.md`
- Modify: `docs/transport.md`
- Modify: `docs/superpowers/specs/2026-12-30-membership-data-management-design.md`（状态 → 已批准）

**内容要点：**
- `.env.example` 追加注释示例：`DATABASE_URL`（默认 sqlite，Postgres 示例 `postgresql+psycopg://user:pass@host:5432/health_expert`）、`SECRET_KEY`、`ACCESS_TOKEN_EXPIRE_MINUTES`、`ADMIN_USERNAME/PASSWORD/EMAIL`。
- `README.md`：快速开始说明首次启动自动迁移 SQLite + 打印默认管理员 `admin / admin123`；登录/注册后进入对话；管理员顶栏「数据管理」设置用户与会员等级；普通用户可在用户菜单自选会员等级；目录表补 `alembic/`、`doors/api/`、`pages/`；开发表补迁移命令 `cd apps/server && alembic upgrade head`。
- `AGENTS.md`：运行/测试表补充数据库/迁移与管理员说明；「动手前要知道」补充：持久化（SQLAlchemy async + Alembic，默认 SQLite，`DATABASE_URL` 切 Postgres）、账号与 JWT（`doors/api`、`doors/deps`、`security.py`）、会员等级（`brain/membership.py`，管理员设置 + 用户自选，`require_membership`/`MembershipGate` 预留）、数据管理后台（Web `/admin`，仅 admin）；说明 `data/` 被忽略。
- `docs/architecture.md`：服务器目录树补 `config.py`/`database.py`/`models/`/`schemas/`/`security.py`/`doors/{deps,bootstrap,api/}`；角色说明补账号与会员；增加「数据管理与会员」一节（等级三档、管理员不变量、会话归属、Key 按账号隔离）。
- `docs/transport.md`：注明 `/api/chat`、`/api/session*` 需要 `Authorization: Bearer`；列出 `/api/auth/*`、`/api/users*` 端点；`/api/meta` 增加 `membershipLevels`；401 行为。
- 设计文档状态改为「已批准」。

- [ ] **Step 1: 更新上述文档**

- [ ] **Step 2: 验证技能/目录检查不受影响**

Run: `npm run check:skills && npm run check:flutter-catalog`
Expected: 通过（未改 catalog/prompts/examples）。

- [ ] **Step 3: Commit**

```bash
git add .env.example .gitignore README.md AGENTS.md docs/architecture.md docs/transport.md docs/superpowers/specs/2026-12-30-membership-data-management-design.md docs/superpowers/plans/2026-12-30-membership-data-management.md
git commit -m "docs: document auth, membership levels and data management system"
```

---

### Task 14: 全量验证与端到端冒烟

**Files:** 无新文件（发现问题则修复并提交）。

- [ ] **Step 1: 跑全部检查**

Run:
```bash
.venv/Scripts/python.exe -m pytest apps/server/tests -q
npm test --silent
npm run typecheck
npm run build
.venv/Scripts/python.exe -m ruff check apps/server scripts
bash scripts/flutter.sh
npm run check
```
Expected: 全部通过（Flutter 已安装则 analyze+test 全绿）。

- [ ] **Step 2: 冒烟启动服务器（临时数据库，端口 8099）**

```bash
TMPDB=$(mktemp -d)/smoke.db
DATABASE_URL="sqlite+aiosqlite:///$TMPDB" .venv/Scripts/python.exe -m uvicorn health_expert.doors.http:app --port 8099 --app-dir apps/server/src &
PID=$!
sleep 4
curl -s http://127.0.0.1:8099/api/meta | grep -o membershipLevels
TOKEN=$(curl -s -X POST http://127.0.0.1:8099/api/auth/login -H 'content-type: application/json' -d '{"username":"admin","password":"admin123"}' | .venv/Scripts/python.exe -c "import sys,json; print(json.load(sys.stdin)['access_token'])")
curl -s http://127.0.0.1:8099/api/users -H "Authorization: Bearer $TOKEN"
curl -s -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:8099/api/chat -H 'content-type: application/json' -d '{"apiKey":"scripted","message":"hi"}'
kill $PID
```
Expected: meta 含 `membershipLevels`；admin 登录拿到 token；`/api/users` 返回含 `admin`、`membership_level: "premium"`；未带 token 的 `/api/chat` 返回 `401`；启动日志有种子管理员提示。

- [ ] **Step 3: 若修改了代码，提交修复**

```bash
git add -A ':!.idea'
git commit -m "chore: fix verification findings"
```
（无修改则跳过。）

---

## Self-Review 记录

- **Spec coverage**：目标（持久化/账号、会员等级、数据管理前后端、全端登录、前端工程化、门控扩展点）分别由 Task 1–5（服务端）、Task 6–9（Web）、Task 10–12（Flutter）、Task 13（文档）覆盖；非目标（AntD、健康记录入库、付费流程、Redis）均未引入。
- **Review Focus 对应测试**：未知等级 fail-closed（Task 1/3/6）、多字节密码与用户名（Task 3/4）、旧 token 失效（Task 2/3）、管理员自锁与种子冲突（Task 4）、Key 按账号与会话归属（Task 5/6）、401 中途过期（Task 6/10/14）。
- **类型/命名一致**：`membership_level`、`membershipLevels`、`is_level`/`atLeast`/`levelLabel`、`deepseekKeyStorageName`、`AuthExpiredEvent`、`require_membership` 全计划同名。
