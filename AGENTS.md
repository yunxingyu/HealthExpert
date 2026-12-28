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

| 检查                     | 命令                                              |
| ------------------------ | ------------------------------------------------- |
| 服务器测试               | `cd apps/server && python -m pytest -q`           |
| 客户端测试               | `npm test`                                        |
| 类型                     | `npm run typecheck`                               |
| Flutter analyze + 测试   | `scripts/flutter.sh`                              |
| 生成文件是否最新         | `npm run check`（skills + Flutter catalog 副本 + Flutter 测试） |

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
- **Key 不进仓库。** DeepSeek Key 放环境变量或浏览器。
