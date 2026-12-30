# HealthExpert 架构

HealthExpert 是一个「AI 健康管家」示例应用，架构取自
[travel-a2ui](https://github.com/a2ui-project/a2ui) 的示例（本仓库是其派生，
沿用 Apache-2.0）。核心思想：**模型不选界面、不填内容、不写协议——它用
A2UI 把界面"画"出来，主机只提供数据。**

## 三个角色

```
浏览器 (React + @a2ui/react)          Python 服务器 (FastAPI)          DeepSeek
Flutter 客户端 (a2ui_core/            ──────────────────────────        ────────
  a2ui_flutter)                   ←SSE→  校验模型输出、展开宏、         ←流式→  chat completions
─────────────────────────────             运行工具、下发数据                      (OpenAI 兼容 API)
渲染 A2UI 消息、报告按压和错误
持有渲染器的"镜子"
```

- **模型（DeepSeek）**：每一回合从健康 catalog 里选组件、写一个 `<a2ui>`
  Express 块；用工具（`log_health` / `log_sleep` / `set_goal`）写健康记录。
- **服务器**：`brain/` 决定发生什么（与传输无关），`doors/` 是传输
  （HTTP + SSE）。模型写的每个块先经过 A2UI SDK 的处理器校验，宏展开后再
  对着渲染器的"镜子"（`RendererState`）校验一遍；被拒绝的块原样送回模型
  重写，**主机从不替模型改界面**。账号、JWT 鉴权、用户与会员等级也在服务器
  （`doors/api/`、`doors/deps.py`、`brain/membership.py`）：`/api/chat` 与会话
  接口要求 `Authorization: Bearer`，`/api/meta` 下发 `membershipLevels`。
- **客户端**：一个纯粹的渲染器。`@a2ui/web_core` 的 `MessageProcessor` 持有
  所有表面，按压变成 A2UI v1.0 的 action 消息，每回合随请求携带
  `a2uiRendererCapabilities` 和 `a2uiRendererDataModel`。Web 与 Flutter 都先
  登录拿 JWT；顶栏用户菜单显示会员等级并可自选，管理员多一个「数据管理」页
  （`/admin`）。

## 服务器内部

```
apps/server/
├── alembic.ini / alembic/   数据库迁移（同步 env，启动时经 asyncio.to_thread 调用；versions/0001_create_users.py）
└── src/health_expert/
    ├── config.py    pydantic-settings：DATABASE_URL（默认 SQLite）、SECRET_KEY、
    │                ACCESS_TOKEN_EXPIRE_MINUTES、ADMIN_USERNAME/PASSWORD/EMAIL
    ├── database.py  SQLAlchemy 2.0 async 引擎、会话工厂、Base、get_db
    ├── models/      ORM 模型（user.py：users 表）
    ├── schemas/     Pydantic 请求/响应（user.py：注册、登录、UserResponse 等）
    ├── security.py  bcrypt 密码哈希 + PyJWT HS256 访问令牌
    ├── deepseek.py  DeepSeek 模型层：OpenAI SDK 流式、工具调用、用量、可读的错误
    ├── scripted.py  脚本模型（DEEPSEEK_API_KEY=scripted）：同样的循环，罐头回复
    ├── sessions.py  会话存储（内存）：健康记录 + 渲染器镜子 + 归属 user_id
    ├── brain/       不关心传输
    │   ├── catalog.py    目录与 A2UI 处理器（SDK 的 A2uiRequestProcessor）
    │   ├── macros.py     宏：TodayOverview() / SleepReport() / StepsGoal()
    │   ├── data.py       主机数据根：/health、/today
    │   ├── health.py     健康记录模型：合并、归一、进度、摘要
    │   ├── ui.py         Canvas（两面镜子）+ Drawing（读取模型输出）
    │   ├── skills.py     系统提示词组装（prompts/*.md + SDK 的 prompt_snippet）
    │   ├── inbound.py    读取渲染器消息（v1.0 action/error/元数据）
    │   ├── membership.py 会员等级定义（free/plus/premium）与 at_least
    │   └── tools/        工具契约（TOOLS）+ 执行（run_tool）
    └── doors/       传输
        ├── http.py       FastAPI：/api/chat (SSE)、/api/meta、/api/catalog、/api/session…
        │                 lifespan：迁移 + 管理员种子
        ├── api/          JSON API：auth.py（/api/auth/*）、users.py（/api/users*）、router.py
        ├── deps.py       get_current_user / require_admin / require_membership
        ├── bootstrap.py  启动时 alembic upgrade head + 默认管理员种子
        ├── turn.py       一回合的代理循环：流式 → 校验 → 工具 → 修正
        ├── settings.py   模型默认值、回合上限
        └── guard.py      服务器自带 Key 的限流 + 登录失败限流（LoginAttempts）
```

## 账号、会员与数据管理

- **持久化**：SQLAlchemy 2.0 async + Alembic，默认 SQLite
  `data/health_expert.db`（`data/` 被 git 忽略），保持 quickstart 零外部依赖；
  `DATABASE_URL` 可切 PostgreSQL（`pip install -e "apps/server[postgres]"`，
  URL 形如 `postgresql+psycopg://user:pass@host:5432/health_expert`）。只有
  `users` 表落库；健康记录与会话仍在内存 `SessionStore`。服务器启动时
  （lifespan）自动执行迁移并无可用管理员时种子创建默认管理员
  （`admin / admin123`，角色 admin、会员等级 premium，凭据以 WARNING 打印）。
- **账号与 JWT**：`POST /api/auth/register`（默认角色 `user`、等级 `free`，注册
  即登录）、`POST /api/auth/login`、`GET /api/auth/me`、
  `PATCH /api/auth/me/membership`。密码用 bcrypt（拒绝超过 72 字节）；令牌是
  PyJWT HS256，payload 只带用户 id 与过期时间；每个请求按 id 查库，用户不存在、
  已禁用或已软删除即 401。同一用户名 5 分钟内失败 10 次返回 429（进程内
  `LoginAttempts`，成功即清除）。角色只有 `admin` 与 `user`。
- **管理员不变量**：「可用管理员」= `role=="admin"` 且启用且未软删除。管理员
  不能把自己的角色改为非 admin、不能禁用或删除自己，也不能把最后一个可用管理员
  降级、禁用或删除（均 400）。删除是软删除（`deleted_at` + `is_active=False`），
  用户名仍被占用。
- **会员等级**（`brain/membership.py`，纯领域、无 IO）：`free` 普通会员
  rank 0「基础健康记录与对话」、`plus` 高级会员 rank 1「进阶健康分析与个性化
  建议」、`premium` 尊享会员 rank 2「保健中心全部高级功能」；`at_least` 按 rank
  比较，未知等级 fail-closed。管理员通过 `/api/users*` 设置任意用户的角色与
  等级；任何登录用户可通过 `PATCH /api/auth/me/membership` 自选等级。等级定义
  经 `/api/meta` 的 `membershipLevels` 下发，客户端据此渲染标签并按 rank 比较。
- **会话归属**：`/api/chat`、`GET /api/session`、`POST /api/session/reset` 均需
  `Authorization: Bearer`。会话首次被访问时绑定当前用户（`Session.user_id`），
  之后其他用户携带同一 `sessionId` 访问返回 403
  `This session belongs to another user`。`/api/meta`、`/api/catalog`、
  `/api/express`、`/api/healthz` 保持公开。
- **DeepSeek Key 按账号隔离**：浏览器 localStorage 与 Flutter 的
  shared_preferences 都用 `health-expert:key:<userId>`，退出时清空内存中的
  Key；旧的全局 `health-expert:key` 不再读取。服务器仍不保存 Key。
- **401 处理**：Web 的 axios 响应拦截器与 `api.ts` 的 `authorizedFetch` 在
  任何带 token 的请求收到 401 时登出并跳转 `/login`（登录/注册接口自身除外）；
  Flutter 的 `chat` 遇到 401 产出 `AuthExpiredEvent`，由 `Agent` 回调清登录态
  回到登录页；启动时 `fetchMe` 只有 401/403 才清除 token，网络故障保留 token
  显示连接失败页。
- **数据管理后台**：Web `/admin`（`AuthGuard` 仅放行 admin，非管理员跳回 `/`）
  的「数据管理」标签页提供用户列表、等级筛选、新建/编辑、行内改会员等级、
  启用/禁用、软删除；后端接口 `/api/users*` 仅 `require_admin` 可用（普通用户
  403）。
- **门控扩展点（预留，尚未使用）**：后端 `doors/deps.py` 的
  `require_membership(required)` 依赖按 `at_least(user.membership_level, required)`
  校验，不足返回 403；前端 `utils/membership.ts` 的 `atLeast(level, required)` /
  `levelLabel(code, levels)` 与组件 `MembershipGate` 按等级显示子节点或锁定
  提示。后续「保健中心」高级功能直接套用即可，无需改数据结构。

## 一回合发生了什么

1. 渲染器把按压/输入、数据模型、能力、表面清单发给 `/api/chat`（带
   `Authorization: Bearer` token）；
2. 服务器先记录事实（屏幕上的编辑、快速记录按钮的按压），再给绑定
   `/health` 的表面补数据（`updateDataModel`）；
3. 消息 = 系统提示（稳定部分，DeepSeek 自动缓存前缀）+ 本回合易变部分
   （记录、今天、屏幕上有什么）；
4. 模型流式回复：文字进聊天流，`<a2ui>` 块进 SDK 处理器 → 校验 → 宏展开 →
   对镜子再校验 → SSE 发给渲染器；
5. 工具调用执行后，记录变了，绑定 `/health` 的表面立即收到新数据——
   面板自己更新，不需要模型重画；
6. 被拒绝的块作为修正语送回模型，最多 6 轮工具调用。

## 与 travel-a2ui 的差异

- **模型**：DeepSeek（OpenAI 兼容 API，`deepseek-chat` 默认）。没有
  Interactions API、没有服务端会话、没有 thinking level——上下文每回合
  重发，DeepSeek 自动做前缀缓存；推理模型（`deepseek-reasoner`）的思考
  内容不进入聊天流。
- **没有 Gemini Live 语音**：DeepSeek 没有实时语音 API；门面只保留打字。
- **Flutter 客户端**：`apps/flutter` 与原版 React 并列，共用 `a2ui_core` /
  `a2ui_flutter` SDK，渲染同一批 A2UI v1.0 消息（`renderers/flutter` 是它
  用的健康 catalog 包）。
- **简化**：无航段/旅程领域模型、无地图、无样本行程回放；脚本模式
  （`scripted.py`）代替 sample-trip 承担"无 Key 演示"。
