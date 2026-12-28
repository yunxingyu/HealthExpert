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

- **没有 Key 也能玩**：在 Key 表单里点「脚本模式」，整个代理循环跑在
  罐头模型上（`scripted.py`），不花一分钱；
- **有 DeepSeek Key**：粘贴即可（只存浏览器 localStorage）；或在环境里设
  `DEEPSEEK_API_KEY`，界面不再询问。

也可以分步跑：`npm run dev:web`（Vite 热更新，:5173 代理到 :8080）+
`uvicorn health_expert.doors.http:app --port 8080 --app-dir apps/server/src`。

## 怎么玩

- 「我今天走了 8432 步，帮我记录一下」——模型调用 `log_health`，指标卡和
  首页面板长出来，数字自己更新；
- 「昨晚 11 点半睡、7 点起」——`log_sleep` + 睡眠报告卡片；
- 「把步数目标设成 8000」——`set_goal` + 进度条；
- 点卡片上的「记 5000 步」——主机快动作，不经过模型；
- 「组件目录」标签页——catalog 和全部工作示例经 SDK 实时渲染，不需要 Key。

## 目录

```
apps/server/      Python 服务器：brain/（代理逻辑）+ doors/（传输）+ deepseek.py
apps/web/         React 客户端（@a2ui/react + @a2ui/web_core）
renderers/react/  @health-expert/renderer：健康目录的 React 渲染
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
| 生成文件是否最新         | `npm run check`                                   |
| 重新生成 skills          | `npm run generate`                                |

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
- **Key 不进仓库**：DeepSeek Key 放环境变量或浏览器。

## 许可

Apache-2.0。本项目派生自 a2ui-project 的 travel-a2ui 示例（保留其版权头）。
