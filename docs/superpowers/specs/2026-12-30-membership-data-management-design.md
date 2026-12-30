# 设计：HealthExpert 后端升级与会员/数据管理系统

日期：2026-12-30 · 状态：已批准

## 意图与为什么

HealthExpert 目前是一个「内存版」演示：服务端只有内存 `SessionStore`，没有数据库、
没有账号体系，Web 端是无路由单页（门面只有 DeepSeek Key 的 KeyGate），Flutter
客户端共用匿名 `/api/chat`。

本次升级参考 mower-auto-test 的分层与前后端技术，把 HealthExpert 变成有持久化、
有账号与数据管理后台的应用；并让**普通用户拥有可设置的会员等级**（管理员可在数据
管理后台设置，普通用户也可自行切换），为后续「保健中心」高级功能的门控或显示管理
做好数据与接口准备。会员等级本身不实现具体高级功能或付费流程。

## 目标 / 非目标 / 反目标

### 目标

- **后端持久化与账号体系**：SQLAlchemy 2.0 async + Alembic，默认 SQLite 文件库
  （保持 `./scripts/quickstart.sh` 零外部依赖），`DATABASE_URL` 可切 PostgreSQL；
  JWT（Bearer）鉴权 + bcrypt 密码哈希；`admin` / `user` 两种角色；首次启动自动
  创建管理员账号。
- **会员等级**：`free`（普通会员，rank 0）/ `plus`（高级会员，rank 1）/
  `premium`（尊享会员，rank 2）；用户表持久化 `membership_level`；管理员可在数据
  管理后台修改任意用户等级；任何登录用户可通过接口自行切换自己的等级；客户端
  可读取等级定义（`/api/meta`）与当前用户等级（登录/`/api/auth/me`）。
- **数据管理后台（前后端）**：`/api/users` 管理接口 + Web 管理页（用户列表、
  新建/编辑、启用/禁用、删除、角色与会员等级设置）。仅 `admin` 可访问。
- **全端登录**：Web 与 Flutter 都先登录再进入 KeyGate/对话；`/api/chat` 与
  会话接口校验 JWT；会话归属当前用户；匿名访问取消。
- **前端工程化**：参考 mower 引入 `react-router-dom` + `zustand` +
  `axios` 的结构模式；界面沿用 HealthExpert 现有 `he-*` 视觉体系，不引入
  Ant Design。
- **为门控预留的扩展点**：后端 `require_membership(level)` 依赖、前端
  `hasMembership()` / `RequireMembership` 门控组件，未来高级功能按等级 rank 比较
  即可接入。

### 非目标（本次不做）

- 不实现任何具体「保健中心」高级功能，也不实现付费/支付/审批流程。
- 不做密码找回、邮箱验证、OAuth、API Token、用户资源分配。
- 不把健康记录/会话迁入数据库（`SessionStore` 仍为内存存储；会话归属用户），
  不新增健康数据管理后台。
- 不做 Ant Design 界面改造；不改动现有 catalog、examples、prompts、skills 生成。
- 不实现登录限流的 Redis 版本（单进程内存限流足够，与内存会话一致）。

### 反目标（什么算失败）

- **不再一键启动**：`./scripts/quickstart.sh` 不应要求 Docker、Redis 或手动迁移。
- **破坏 Flutter 或现有 A2UI 协议/渲染**：catalog、SSE 事件、A2UI 消息不变。
- **视觉割裂**：管理后台/登录页必须与现有 HealthExpert 界面同一套 `he-*` 风格。
- **权限漏洞**：普通用户不能调用管理接口；不能禁用/删除自己或最后一个管理员；
  软删除/禁用用户不能登录或继续用旧 token。

## 约束

- Python 3.11+（本机 3.14.6）、Node 20+（本机 24）、Flutter 3.52（已安装）。
- 依赖选择需照顾 Python 3.14：密码哈希直接用 `bcrypt`（不引入
  passlib，避免其在 3.13+/bcrypt 4.x 的兼容问题）；JWT 用 `PyJWT`（HS256，
  纯 Python，避免 python-jose 旧依赖在 3.14 的风险）；限流不依赖 Redis。
- 既有测试与检查必须保持通过：`cd apps/server && python -m pytest -q`、
  `npm test`、`npm run typecheck`、`scripts/flutter.sh`、`npm run check`。
- SQLite 与 PostgreSQL 共用一套 ORM/迁移：用 SQLAlchemy 通用类型（`Uuid`、
  `JSON`、`DateTime(timezone=True)`），不用 PostgreSQL 专有类型（JSONB/UUID）。
- `brain/` 仍不感知传输与数据库：会员等级定义放 `brain/membership.py`（纯领域），
  鉴权/路由在 `doors/`；门面导入 brain，绝不反向。
- 生成文件（`skills/`、`renderers/flutter/assets/catalog.json`）不手改。

## 方案

四项关键选择已在对话中确认：

- **存储**：SQLAlchemy 2.0 async + Alembic + JWT/bcrypt，默认 SQLite（`aiosqlite`），
  `DATABASE_URL` 可指向 PostgreSQL（`psycopg`，可选依赖 `[postgres]`）。
- **登录范围**：全端登录——Web 与 Flutter 都先登录；`/api/chat` 等接口校验
  Bearer JWT。
- **会员等级权限**：管理员在数据管理后台设置任意用户等级 + 普通用户可自行切换
  自己的等级（演示友好）。
- **后台 UI**：沿用 HealthExpert 的 `he-*` 设计体系，引入
  `react-router-dom` + `zustand` + `axios` 的架构模式，不引入 Ant Design。

排除的方案：

- 照搬 mower 的 PostgreSQL + Redis + Docker：破坏零依赖 quickstart，且 Redis 仅
  用于登录限流，收益不值。
- 引入 Ant Design 5：与现有自定义视觉体系冲突，并要处理 React 19 兼容补丁。
- 仅管理后台登录 / 仅管理员设置等级：无法按登录用户真实门控或演示门控效果；
  用户已在对话中选择「全端登录」与「管理员设置 + 用户自选」。

## 会员等级模型

定义在 `apps/server/src/health_expert/brain/membership.py`（纯领域、无 IO）：

```python
@dataclass(frozen=True)
class Level:
    code: str      # free / plus / premium
    label: str     # 普通会员 / 高级会员 / 尊享会员
    rank: int      # 0 / 1 / 2
    description: str
```

- `LEVELS` 按 rank 升序；`DEFAULT_LEVEL = "free"`；校验函数 `is_level(code)`；
  `rank_of(code)`；`at_least(level, required) -> bool`（按 rank 比较）；
  `describe_levels()` 供 `/api/meta` 输出 `{code, label, rank, description}` 列表。
- 用户表 `membership_level` 字符串列，默认 `free`；自动创建的管理员种子为
  `premium`。`role` 为 `admin` / `user`。
- 门控扩展点（不现在使用）：
  - 后端：`doors/deps.py` 提供 `require_membership(required: str)` 依赖工厂，
    基于 `at_least(user.membership_level, required)`，不足返回 403。
  - 前端：`apps/web/src/utils/membership.ts` 提供 `atLeast(level, required)` /
    `levelLabel(code, levels)`；`components/MembershipGate.tsx`（组件名
    `MembershipGate`）按等级显示子节点或锁定提示。未来保健中心高级功能直接套用，
    无需改数据结构。

## 后端设计

### 目录与分层（镜像 mower 的 api / models / schemas / services 分层）

```
apps/server/src/health_expert/
├── config.py              pydantic-settings：DATABASE_URL、SECRET_KEY、
│                          ACCESS_TOKEN_EXPIRE_MINUTES、ADMIN_USERNAME/PASSWORD/EMAIL
├── database.py            async engine / async_session / Base / get_db；创建 sqlite 目录
├── models/user.py         User ORM
├── schemas/user.py        UserCreate / UserUpdate / UserLogin / RegisterRequest /
│                          UserResponse / TokenResponse / MembershipUpdate
├── security.py            bcrypt 哈希/校验（72 字节上限）、PyJWT 签发/解码
├── brain/membership.py    等级定义与 at_least（纯领域）
└── doors/
    ├── api/router.py      聚合 auth / users 路由
    ├── api/auth.py        /api/auth/login|register|me|me/membership
    ├── api/users.py       /api/users*（admin only）
    ├── deps.py            get_current_user / require_admin / require_membership
    ├── http.py            既有端点 + include_router(api_router, prefix="/api")；
    │                      lifespan：迁移 + 管理员种子；chat/session 加鉴权
    └── guard.py           追加进程内登录失败限流（LoginAttempts）
```

`config.py` 用 `pydantic_settings.BaseSettings`，`env_file=ROOT/".env"`：
`DATABASE_URL` 默认 `sqlite+aiosqlite:///<仓库根>/data/health_expert.db`；
`SECRET_KEY` 默认 `change-me-in-production`（启动时告警，同 mower）；
`ACCESS_TOKEN_EXPIRE_MINUTES=1440`；`ADMIN_USERNAME=admin`、
`ADMIN_PASSWORD=admin123`、`ADMIN_EMAIL=admin@example.com`。
`doors/settings.py` 的模型默认值保持不变。

### 数据模型 `User`

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | UUID（SQLAlchemy `Uuid`） | 主键；管理员种子用固定 UUID `00000000-0000-0000-0000-000000000001`（同 mower） |
| username | String(100) unique index | 登录名；唯一（含已软删除用户） |
| display_name | String(100) nullable | 昵称 |
| email | String(255) nullable | 可选，不校验唯一（同 mower 的宽松语义） |
| password_hash | String(255) | bcrypt |
| role | String(20) | `admin` / `user`，默认 `user` |
| membership_level | String(20) | 默认 `free`，取值范围见 `brain/membership.py` |
| is_active | Boolean | 默认 true |
| deleted_at | DateTime(tz) nullable | 软删除标记；非空即删除并拒绝登录/旧 token |
| last_login_at | DateTime(tz) nullable | 上次成功登录时间 |
| created_at / updated_at | DateTime(tz) | 服务器默认时间 |

### Alembic 与启动

- `apps/server/alembic.ini` + `apps/server/alembic/env.py`（异步引擎，`target_metadata =
  Base.metadata`，导入 `models`）+ `alembic/versions/0001_create_users.py`。
- `doors/http.py` 的 lifespan 启动时：创建 sqlite 数据目录 → 以编程方式执行
  `alembic upgrade head` → 若无未删除管理员则创建默认管理员（日志打印用户名/密码，
  同 mower 的 `_init_admin_account`）。因此 `quickstart.sh`、uvicorn 直接启动、
  `npm run dev:web` 均无需手动迁移。
- 同时保留命令行能力：`cd apps/server && alembic upgrade head`（alembic.ini 的
  `script_location` 相对 apps/server）；测试用临时 sqlite 文件跑迁移。
- `data/` 加入 `.gitignore`。
- 迁移与模型需在 SQLite 与 PostgreSQL 上均成立；`psycopg[binary]` 作为可选依赖
  `[project.optional-dependencies].postgres`。

### 认证与授权

- **密码**：`security.hash_password` / `verify_password` 直接用 `bcrypt`；显式拒绝
  >72 字节密码（400，沿用 mower 的理由）。
- **JWT**：`PyJWT` HS256，payload `{"sub": str(user.id), "exp": ...}`；
  `OAuth2PasswordBearer(tokenUrl="/api/auth/login")` 从 `Authorization: Bearer` 读取。
  每次请求查库：用户不存在 / 已软删除 / `is_active=False` → 401。
- **端点**：
  - `POST /api/auth/register`：公开。`{username, password, display_name?}`；
    用户名冲突 409；密码规则见上；创建 `role=user`、`membership_level=free`；
    返回 `TokenResponse`（注册即登录）。
  - `POST /api/auth/login`：`{username, password}`；失败限流（同一用户名 5 分钟内
    最多 10 次，成功清除；超限 429，进程内 `LoginAttempts`）；凭据错 401
    `Invalid credentials`；已删除 403 `Account deleted`；已禁用 403
    `Account disabled`（与 mower 文案一致，前端映射中文）；成功更新
    `last_login_at`，返回 `TokenResponse {access_token, token_type:"bearer", user}`。
  - `GET /api/auth/me`：当前用户 `UserResponse`。
  - `PATCH /api/auth/me/membership`：`{membership_level}`；任何登录用户可把自己的
    等级切到任一合法等级（用户自选）；非法等级 422/400；返回更新后的 `UserResponse`。
  - `GET /api/users`（admin）：未删除用户列表，按 `created_at` 排序。
  - `POST /api/users`（admin）：创建用户（username、password、display_name?、
    email?、role、membership_level、is_active?），201；用户名冲突 409。
  - `PATCH /api/users/{id}`（admin）：可改 display_name、email、password、role、
    membership_level、is_active；非法 membership_level 400/422。管理员不变量见下。
    返回更新后的 `UserResponse`。
  - `DELETE /api/users/{id}`（admin）：不能删自己（400）；管理员不变量见下；
    软删除（`deleted_at=now`、`is_active=False`），204。
  - `GET /api/meta`：新增 `membershipLevels`（`brain.membership.describe_levels()`），
    仍为公开、`no-store`；其余字段不变。
  - `UserResponse` 字段：id、username、display_name、email、role、
    membership_level、is_active、created_at、last_login_at（不含 password_hash）。
- **管理员不变量（我的决定）**：「可用管理员」= `role=="admin"` 且 `is_active` 且
  `deleted_at is None`。系统任何时刻至少保留一个可用管理员：
  - `PATCH /api/users/{id}`：不能把自己的 `role` 改为非 admin、不能把自己
    `is_active` 设为 False（400，避免自我锁死）；若目标当前是可用管理员，且本次
    修改会令其不再是可用管理员（改角色或禁用），而除此之外已无可用管理员 → 400。
  - `DELETE /api/users/{id}`：不能删自己（400）；若目标是可用管理员且删除后已无
    可用管理员 → 400。已禁用/已删除的管理员不计入可用管理员。
  - 启动种子：仅当不存在可用管理员时创建默认管理员；若 `ADMIN_USERNAME` 已被
    占用（含软删除用户，用户名唯一），记录错误日志并跳过创建，不让启动失败
    （正常 API 路径受上述不变量保护，不会出现无可用管理员的局面）。
- **聊天与会话鉴权**：
  - `/api/chat`、`GET /api/session`、`POST /api/session/reset` 都依赖
    `get_current_user`（缺/无效 token → 401）。
  - `Session` 记录 `user_id`；首次访问绑定当前用户，之后其他用户访问该
    `sessionId` → 403；`/api/session/reset` 同样校验归属。
  - `/api/meta`、`/api/catalog`、`/api/express`、`/api/healthz` 保持公开。
  - 健康记录仍由 `SessionStore` 内存保存、`resume.health` 往返不变。

### 依赖

`apps/server/pyproject.toml` dependencies 增加：
`sqlalchemy[asyncio]>=2.0.40,<3`、`aiosqlite>=0.20,<1`、`alembic>=1.15,<2`、
`pydantic-settings>=2.9,<3`、`bcrypt>=4.0,<6`、`PyJWT>=2.10,<3`；
optional-dependencies：`postgres = ["psycopg[binary]>=3.2,<4"]`。dev 现有
`pytest/httpx/ruff` 不变。

## Web 前端设计

### 结构与技术

- 新增依赖：`react-router-dom`（^7）、`zustand`（^5）、`axios`（^1）。
- 目录：

```
apps/web/src/
├── api.ts                 既有传输 + SSE（chat/session 请求带 Authorization）；
│                          追加 auth/users/membership 请求函数与类型
├── api/client.ts          axios 实例：baseURL /api、请求拦截器附 Bearer token、
│                          响应拦截器 401 登出并跳 /login（登录/注册接口除外）
├── stores/authStore.ts    zustand：token/user 持久化 localStorage
│                          （health-expert:token / health-expert:user），
│                          setAuth / setUser / logout / refreshMe
├── utils/membership.ts    atLeast(level, required)、levelLabel、LEVEL 类型
├── components/AuthGuard.tsx      未登录 → /login；/admin 需 admin，非 admin → /
├── components/UserMenu.tsx       顶栏用户菜单：用户名、会员等级徽章、切换等级
│                                 （普通用户自选）、退出登录
├── components/MembershipModal.tsx 等级选择弹窗（普通用户自选/展示）
├── components/MembershipGate.tsx  未来门控组件 MembershipGate：children 或锁定提示
├── pages/LoginPage.tsx    登录 / 注册（同页切换），he-* 风格
├── pages/AdminPage.tsx    数据管理页：用户管理（表 + 统计/筛选）
├── pages/UserManagementPage.tsx 用户表、新建/编辑弹窗、行内快捷改等级、
│                          启用/禁用、删除确认
├── App.tsx                路由：/login、/（主壳：对话/目录）、/catalog、/admin
└── styles.css             追加 auth / 管理台 / 会员徽章样式（he-* token）
```

- 主壳（现有 header + tabs）保留：导航增加「数据管理」（仅 admin 可见）；
  右侧保留模型/主题选择与 Key 按钮，新增 `UserMenu`。KeyGate 仍在未设置
  DeepSeek Key 时出现（登录之后）。
- 启动时：有 token 则 `GET /api/auth/me` 刷新用户（失效由拦截器登出跳转）；
  `meta.membershipLevels` 供下拉/标签使用。
- **DeepSeek Key 按账号隔离（我的决定）**：localStorage 键为
  `health-expert:key:<userId>`（Flutter 的 shared_preferences 同键名），登录后
  按当前用户读取；退出时清空内存中的 Key 并回登录页，下一个账号读自己的 Key，
  没有就进 KeyGate。旧的全局 `health-expert:key` 不再读取。
- **401 的统一处理（我的决定）**：任何携带 token 的请求（axios 的 JSON 请求与
  `api.ts` 里走 `fetch` 的 SSE/session 请求）收到 401 都触发
  `authStore.logout()` 并跳转 `/login`；`api.ts` 提供共享的
  `authorizedFetch` 处理这一分支，聊天中途 token 过期/用户被禁用也会被登出。

### 页面草图（沿用现有玻璃质感浅色/深色主题）

登录/注册页（`/login`）：

```
        ┌──────────────────────────────┐
        │   [BrandMark]  HealthExpert  │
        │   AI 健康管家                 │
        │  ┌────────────────────────┐  │
        │  │  登录 ｜ 注册           │  │
        │  │  用户名 [__________]    │  │
        │  │  密码   [__________]    │  │
        │  │  [        登录        ] │  │
        │  └────────────────────────┘  │
        └──────────────────────────────┘
```

数据管理页（`/admin`，仅管理员）：

```
对话 | 组件目录 | 数据管理            [模型▾] [主题▾] [用户名 ▾ 退出]
────────────────────────────────────────────────────────────────
数据管理 · 用户管理                         [＋ 新建用户]
[全部用户 12] [普通会员 8] [高级会员 3] [尊享会员 1]
┌────────┬──────┬──────┬──────────┬──────┬────────┬──────────────┐
│ 用户名  │ 昵称 │ 角色 │ 会员等级  │ 状态 │ 上次登录│ 操作          │
│ alice  │ 小艾 │ 用户 │ [高级会员▾]│ 启用 │ 12-30  │ 编辑 禁用 删除 │
│ admin  │ 管理 │ 管理员│ 尊享会员  │ 启用 │ 12-30  │ 编辑 禁用      │
└────────┴──────┴──────┴──────────┴──────┴────────┴──────────────┘
```

- 行内「会员等级」为下拉，选中即 `PATCH /api/users/{id}` 快捷设置；新建/编辑弹窗
  里也有角色、会员等级字段（等级附带说明文案）。
- 顶栏会员徽章点击打开 `MembershipModal`：列出三档等级及说明，普通用户可自选
  切换（`PATCH /api/auth/me/membership`），成功后更新 authStore 与徽章。

## Flutter 客户端设计

- `api.dart`：解析 `/api/meta` 的 `membershipLevels`；新增 `User`、
  `MembershipLevel`、`AuthResult` 与 `login` / `register` / `fetchMe` /
  `updateMyMembership`；`chat` 与其他需鉴权请求带 `Authorization: Bearer`；
  服务器 `detail` 错误转可读消息；`fetchMe` 抛出带 HTTP 状态码的异常类型
  （网络/传输错误与 401/403 可区分）。
- `main.dart`：启动读取 meta + shared_preferences 中的 token（`health-expert:token`）；
  有 token 则 `fetchMe` 校验：**仅 401/403 清除 token 并回登录页；网络不可达等
  其他失败保留 token，显示既有连接失败页（我的决定）**；无登录态显示
  `AuthPage`；登录后进入既有 KeyGate → ChatPage 流程。DeepSeek Key 按账号隔离
  （`health-expert:key:<userId>`），退出时清空内存 Key 并清除登录态。
- **401 的统一处理**：`chat()` 收到 401 时不作为普通 `ErrorEvent`，而是产出新的
  `AuthExpiredEvent`；`Agent` 收到后回调根组件清 token/user 并回到 `AuthPage`
  （与 Web 一致）。
- 新增 `ui/auth_page.dart`：登录/注册切换，视觉沿用 KeyGatePage 的健康主题风格。
- `ui/chat_page.dart`：顶栏增加用户入口（用户名、会员等级徽章），弹出层可自选
  会员等级、退出登录。
- 既有 agent/surfaces/chat 测试更新适配 token 参数；新增 auth 相关测试。

## 测试

- **服务端（pytest，临时 sqlite 文件）**：
  - `test_membership.py`：等级定义、`at_least`、`describe_levels`。
  - `test_auth.py`：注册/登录/me、错误密码 401、禁用/软删除 403、登录限流 429、
    旧 token 对禁用用户 401、用户自选等级、`require_membership` 403/200。
  - `test_users_api.py`：仅 admin 可访问（user 403）、CRUD、会员等级修改、
    用户名冲突 409、不能禁用/删除自己、不能禁用/删除最后一个管理员、软删除后
    列表不显示且不能登录。
  - `test_http_auth.py`：`/api/chat`、`/api/session*` 无 token 401；带 token
    （scripted key）可完成一回合；会话跨用户访问 403。
  - `test_migrations.py`：fresh sqlite 执行 alembic upgrade head 成功、表结构存在。
  - 既有测试全部保持通过。
- **Web（vitest）**：`membership.test.ts`（rank 比较/标签）；`authStore.test.ts`
  （持久化/登出/刷新，happy-dom 环境）。`npm run typecheck` 通过。
- **Flutter**：`scripts/flutter.sh` 干净；既有测试适配登录态；新增登录页/用户
  等级相关 widget 测试。
- **全量**：`npm test`、`npm run check` 通过。

## 文档与工程接线

- `docs/architecture.md`：补充持久化/账号/会员/数据管理后台、服务器目录结构、
  传输 `Authorization` 说明。
- `docs/transport.md`：`/api/chat` 与会话端点需 Bearer；列出 auth/users 端点。
- `README.md` / `AGENTS.md`：默认管理员账号与首次启动日志、会员等级、数据管理
  入口、迁移命令、测试与数据库说明。
- `.env.example`：补充 `DATABASE_URL`、`SECRET_KEY`、`ADMIN_*`、
  `ACCESS_TOKEN_EXPIRE_MINUTES` 示例。
- `.gitignore` 增加 `data/`。
- `scripts/quickstart.sh` 不需要改（启动时自动迁移 + 种子），仅在输出提示中可提及
  默认管理员登录信息；`scripts/setup.sh` 安装命令不变（pyproject 已含依赖）。

## 留给构建者的

- 各接口错误文案、表单校验提示的具体中文措辞（保持与现有界面语气一致）。
- 登录页、管理表格、弹窗的具体布局与样式细节（以 `he-*` token 为准）。
- 测试用例的细分与断言细节。
- Alembic 文件内部写法（异步 env 的具体组织，沿用 mower 的 env.py 模式即可）。
