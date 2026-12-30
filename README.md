# HealthExpert — AI 健康管家

一个基于 [A2UI](https://a2ui.org) 的 AI 健康管家示例：模型（**DeepSeek**）不选界面、
不填内容——它每一回合用 A2UI 把界面"画"出来（指标卡、目标进度、睡眠报告），
React 客户端渲染，服务器只提供数据和校验。

架构与代码派生自 [travel-a2ui](https://github.com/a2ui-project/a2ui) 示例
（Apache-2.0）；领域从行程规划换成健康管理，模型层从 Gemini 换成
DeepSeek 的 OpenAI 兼容 API。细节见 [docs/architecture.md](docs/architecture.md)。

## 快速开始

```bash
./scripts/quickstart.sh
```

需要 Python 3.11+ 和 Node 20+。然后打开 http://127.0.0.1:8080：

- **先登录**：首次启动会自动在 SQLite（`data/health_expert.db`）上执行数据库
  迁移，并创建默认管理员 `admin / admin123`（启动日志以 WARNING 级别打印；
  生产环境请用 `ADMIN_USERNAME` / `ADMIN_PASSWORD` / `SECRET_KEY` 等环境变量
  覆盖）。在登录页注册新账号（普通用户，默认「普通会员」）或直接用管理员登录，
  登录后进入对话；
- **没有 Key 也能玩**：登录后在 Key 表单里点「脚本模式」，整个代理循环跑在
  罐头模型上（`scripted.py`），不花一分钱；
- **有 DeepSeek Key**：粘贴即可（按账号存在浏览器 localStorage，键为
  `health-expert:key:<userId>`）；或在环境里设 `DEEPSEEK_API_KEY`，界面不再
  询问。

也可以分步跑：`npm run dev:web`（Vite 热更新，:5173 代理到 :8080）+
`uvicorn health_expert.doors.http:app --port 8080 --app-dir apps/server/src`。

## 会员与数据管理

- **会员等级**（`apps/server/src/health_expert/brain/membership.py`）：
  `free` 普通会员（rank 0）、`plus` 高级会员（rank 1）、`premium` 尊享会员
  （rank 2）。新注册账号默认 `free`，默认管理员为 `premium`。等级用于后续
  「保健中心」高级功能的门控或显示管理。
- **管理员**：顶栏「数据管理」标签页（`/admin`）可新建、编辑、启用/禁用、删除
  用户，设置角色与会员等级（表格内可直接选等级）。系统始终至少保留一个可用
  管理员，管理员不能禁用/删除/降级自己。
- **普通用户**：点击顶栏用户菜单中的会员徽章，可自选会员等级。

## 怎么玩

- 「我今天走了 8432 步，帮我记录一下」——模型调用 `log_health`，指标卡和
  首页面板长出来，数字自己更新；
- 「昨晚 11 点半睡、7 点起」——`log_sleep` + 睡眠报告卡片；
- 「把步数目标设成 8000」——`set_goal` + 进度条；
- 点卡片上的「记 5000 步」——主机快动作，不经过模型；
- 「组件目录」标签页——catalog 和全部工作示例经 SDK 实时渲染，不需要 Key。

## 目录

```
apps/server/      Python 服务器：brain/（代理逻辑）+ doors/（传输、账号与用户管理 API）
  alembic/        数据库迁移（启动时自动执行）
  src/health_expert/
    config.py     pydantic-settings：DATABASE_URL、SECRET_KEY、ADMIN_*
    database.py   SQLAlchemy 2.0 async 引擎、会话与 Base
    models/       ORM 模型（users 表）
    schemas/      Pydantic 请求/响应
    security.py   bcrypt 密码哈希 + PyJWT HS256 访问令牌
    doors/api/    /api/auth/* 与 /api/users* 路由
apps/web/         React 客户端（@a2ui/react + @a2ui/web_core；pages/ 登录与数据管理，
                  stores/ 认证状态，api/client.ts axios）
apps/flutter/     Flutter 客户端（登录页、对话与会员菜单）
renderers/react/  @health-expert/renderer：健康目录的 React 渲染
renderers/flutter/ 健康 catalog 的 Flutter 渲染包
catalogs/a2ui-health/  catalog.json（源）+ agent-components.json + examples/（源）
prompts/          系统提示词（role/flow/data/surface-*）
skills/           由 SDK SkillGenerator 生成（npm run generate）
scripts/          quickstart / setup / build_skills
docs/             架构与传输协议
```

## 开发

| 检查                     | 命令                                              |
| ------------------------ | ------------------------------------------------- |
| 服务器测试               | `cd apps/server && python -m pytest -q`           |
| 客户端与渲染器测试       | `npm test`                                        |
| 类型                     | `npm run typecheck`                               |
| Flutter analyze + 测试   | `scripts/flutter.sh`                              |
| 生成文件是否最新         | `npm run check`                                   |
| 重新生成 skills          | `npm run generate`                                |
| 数据库迁移               | `cd apps/server && alembic upgrade head`（启动时已自动执行） |

服务器启动时会自动迁移数据库并创建默认管理员 `admin / admin123`（可用
`ADMIN_USERNAME` / `ADMIN_PASSWORD` / `ADMIN_EMAIL` 覆盖）。默认数据库是仓库
根的 SQLite 文件 `data/health_expert.db`（`data/` 已被 git 忽略）；切到
PostgreSQL 需要安装 `[postgres]` 可选依赖并设置 `DATABASE_URL`：

```bash
pip install -e "apps/server[postgres]"
export DATABASE_URL=postgresql+psycopg://user:pass@host:5432/health_expert
```

配置项示例见 `.env.example`：数据库与账号相关的六项（`DATABASE_URL`、
`SECRET_KEY`、`ACCESS_TOKEN_EXPIRE_MINUTES`、`ADMIN_*`）由 pydantic-settings
读取，可放进仓库根 `.env`（复制 `.env.example` 为 `.env`）或直接设环境变量；
`DEEPSEEK_API_KEY`、`DEEPSEEK_BASE_URL`、`DEFAULT_MODEL`、`PORT`、
`PUBLIC_NAME`、`SHARED_KEY_TURNS_PER_HOUR` 只从进程环境读取，需 `export`
（服务器不读 `.env` 里的这些项，`quickstart.sh` 也不会加载 `.env`）。

## 约定

- **生成的文件不手改**：`skills/` 来自 `scripts/build_skills.py`（SDK 的
  SkillGenerator，跑在服务器的处理器上）。改了 catalog 或 examples 就
  重新生成，`npm run check` 会拦住漂移。
- **工作示例是源**：`catalogs/a2ui-health/examples/*.json` 是 A2UI wire
  JSON，SDK 把它们解编译进提示词；`apps/server/tests/test_examples.py` 和
  渲染器测试两边校验。
- **界面由模型驱动**：不要在任何客户端硬编码界面，也不要在服务器组装
  界面。要加界面能力，加 catalog 组件或宏（`brain/macros.py`）。
- **渲染器 → 代理是 A2UI v1.0**：按压和错误都是 v1.0 消息，每个请求携带
  `a2uiRendererCapabilities` 和 `a2uiRendererDataModel`。
- **Key 不进仓库**：DeepSeek Key 放环境变量或浏览器（按账号存储）；生产环境
  务必更换 `SECRET_KEY` 与默认管理员密码。

## 许可

Apache-2.0。本项目派生自 a2ui-project 的 travel-a2ui 示例（保留其版权头）。
