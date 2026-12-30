# Working in this repository

HealthExpert 是一个基于 [A2UI](https://a2ui.org) 的示例应用：AI 健康管家，
其代理用界面（指标卡、进度条、睡眠报告）回答，React 客户端渲染，服务器
负责校验与数据。模型是 DeepSeek（OpenAI 兼容 API）。架构派生自
travel-a2ui（见 README 与 docs/architecture.md）。

## 运行、测试

```bash
./scripts/quickstart.sh     # 安装、构建、启动 http://127.0.0.1:8080
```

无 DeepSeek Key 时用脚本模式（Key 表单点「脚本模式」，或
`DEEPSEEK_API_KEY=scripted`）：整个代理循环跑在罐头模型上。开发时
`npm run dev:web` 用 Vite 热更新（:5173 代理到 :8080），服务器单独跑是
`.venv/Scripts/python.exe -m uvicorn health_expert.doors.http:app --port 8080 --app-dir apps/server/src`。

首次启动自动在 SQLite（`data/health_expert.db`，`data/` 已被忽略）上执行迁移
并创建默认管理员 `admin / admin123`（`ADMIN_USERNAME` / `ADMIN_PASSWORD` /
`ADMIN_EMAIL` 可覆盖，凭据在启动日志 WARNING 打印）。所有对话与会话接口都要
`Authorization: Bearer`，开发时直接调 `/api/chat` 需先 `POST /api/auth/login`
拿 token。

| 检查                     | 命令                                              |
| ------------------------ | ------------------------------------------------- |
| 服务器测试               | `cd apps/server && python -m pytest -q`           |
| 客户端测试               | `npm test`                                        |
| 类型                     | `npm run typecheck`                               |
| Flutter analyze + 测试   | `scripts/flutter.sh`                              |
| 生成文件是否最新         | `npm run check`（skills + Flutter catalog 副本 + Flutter 测试） |
| 数据库迁移               | `cd apps/server && alembic upgrade head`（启动时自动执行） |

## 动手前要知道

- **生成的文件不手改。** `skills/` 来自 `scripts/build_skills.py`（SDK 的
  `SkillGenerator`，跑在服务器的处理器上）。改 catalog 或 examples 后
  `npm run generate`，`npm run check` 会拦住漂移。
- **工作示例是源。** `catalogs/a2ui-health/examples/*.json` 是 A2UI wire
  JSON，SDK 解编译进提示词；`apps/server/tests/test_examples.py` 校验它们。
- **界面由模型驱动。** 每个表面都由模型从 catalog 和宏
  （`brain/macros.py`：数据根上的模板）组装；服务器只提供数据
  （对绑定根下发 `updateDataModel`）并对渲染器镜子校验每条消息，被拒绝的
  块送回模型重写，绝不替它改。不要硬编码界面，要加组件或宏。
- **渲染器 → 代理是 A2UI v1.0。** 按压和错误是 v1.0 action/error 消息，
  每个请求携带 `a2uiRendererCapabilities` 和 `a2uiRendererDataModel`。
  传输格式见 `docs/transport.md`。
- **服务器的两半。** `apps/server/src/health_expert/brain/` 决定发生什么；
  `doors/` 是传输（HTTP + SSE）。门面导入 brain，绝不反向。
- **模型层。** `deepseek.py` 是 DeepSeek（OpenAI SDK，base_url 默认
  https://api.deepseek.com，`DEEPSEEK_BASE_URL` 可换代理）；`scripted.py`
  是罐头模型，供演示和测试。DeepSeek 无服务端会话：上下文每回合重发，
  自动前缀缓存。
- **官方 SDK。** 渲染用 `@a2ui/react` + `@a2ui/web_core`；解析、校验、
  生成 skills 用 A2UI Python SDK（`A2uiRequestProcessor`、`RendererState`、
  `SkillGenerator`）。不要自己重写协议逻辑。
- **Flutter 客户端。** 与 React 并列的另一个渲染器，用官方 Dart SDK
  （`a2ui_core` / `a2ui_flutter`，协议 v1.0）：`renderers/flutter/` 是健康
  组件 + `equals` + 主题的包，`assets/catalog.json` 是 `scripts/sync_flutter_catalog.py`
  同步生成的副本（不手改，`npm run check` 拦漂移）；`apps/flutter/` 是
  App，Windows 桌面优先，`--dart-define=HEALTH_SERVER=http://host:port`
  可换服务器地址。无 Key 时同样点「脚本模式」。
- **持久化与账号。** SQLAlchemy 2.0 async + Alembic，默认 SQLite
  （`data/health_expert.db`）；`DATABASE_URL` 切 PostgreSQL（先
  `pip install -e "apps/server[postgres]"`，再用
  `postgresql+psycopg://…`）。`config.py` 用 pydantic-settings 读环境或仓库根
  `.env`（示例见 `.env.example`）。迁移与管理员种子由 `doors/bootstrap.py`
  在服务器启动（lifespan）时自动执行；`alembic.ini` 路径相对 `apps/server`。
  目前只有 `users` 表落库，健康记录与会话仍在内存 `SessionStore`。
- **账号与 JWT。** `security.py`（bcrypt 直接哈希、PyJWT HS256）、
  `models/user.py`、`schemas/user.py`、`doors/deps.py`（`get_current_user` /
  `require_admin` / `require_membership`）、`doors/api/`（`auth.py` 注册/登录/
  me/自选会员，`users.py` 管理接口）。默认管理员只在没有可用管理员时种子创建；
  登录失败按用户名限流（5 分钟 10 次，进程内 `guard.LoginAttempts`，超限 429）；
  注册按来源地址限流（每小时 30 次，`REGISTER_PER_HOUR` 可调，超限 429）。
  管理员不变量：不能禁用/删除/降级自己，不能移除最后一个可用管理员。每次请求
  按 token 里的用户 id 查库，禁用或软删除立即生效（401）。
- **会员等级。** `brain/membership.py`（纯领域）：`free` 普通会员 rank 0、
  `plus` 高级会员 rank 1、`premium` 尊享会员 rank 2；`at_least` 按 rank 比较，
  未知等级 fail-closed。管理员可在数据管理后台改任意用户等级，任何登录用户
  可通过 `PATCH /api/auth/me/membership` 自选等级。后续「保健中心」高级功能用
  后端 `require_membership(level)` 依赖和前端 `MembershipGate` / `atLeast`
  （`apps/web/src/utils/membership.ts`）按等级门控；等级定义由 `/api/meta` 的
  `membershipLevels` 下发。
- **数据管理后台。** Web `/admin`（`pages/AdminPage.tsx`、
  `UserManagementPage.tsx`）仅 admin 可进（`AuthGuard` 非管理员跳回 `/`），
  后端 `/api/users*` 仅 `require_admin`；界面沿用 `he-*` 视觉体系。
- **A2UI 协议不变。** catalog、SSE 事件、A2UI 消息都不变；变化只在鉴权：
  `/api/chat`、`GET /api/session`、`POST /api/session/reset` 需
  `Authorization: Bearer <JWT>`（会话首次访问绑定用户，他人访问 403）；
  `/api/meta` 增加 `membershipLevels`；`/api/meta`、`/api/catalog`、
  `/api/express`、`/api/healthz` 仍公开。
- **Key 不进仓库。** DeepSeek Key 放环境变量或浏览器；浏览器/Flutter 按账号
  存为 `health-expert:key:<userId>`（旧的全局 `health-expert:key` 不再读取）。
  登录态：Web 在 localStorage 存 `health-expert:token` 与 `health-expert:user`；
  Flutter 只存 `health-expert:token`，用户信息启动时经 `/api/auth/me` 取回。
  Web 的 axios 拦截器与 `authorizedFetch` 在任何 401 时登出并跳 `/login`；
  Flutter 对话流收到 401 产出 `AuthExpiredEvent` 回到登录页，启动时 `fetchMe`
  只有 401/403 才清除 token。
