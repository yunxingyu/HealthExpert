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
  重写，**主机从不替模型改界面**。
- **客户端**：一个纯粹的渲染器。`@a2ui/web_core` 的 `MessageProcessor` 持有
  所有表面，按压变成 A2UI v1.0 的 action 消息，每回合随请求携带
  `a2uiRendererCapabilities` 和 `a2uiRendererDataModel`。

## 服务器内部

```
apps/server/src/health_expert/
├── deepseek.py    DeepSeek 模型层：OpenAI SDK 流式、工具调用、用量、可读的错误
├── scripted.py    脚本模型（DEEPSEEK_API_KEY=scripted）：同样的循环，罐头回复
├── sessions.py    会话存储（内存）：健康记录 + 渲染器镜子
├── brain/         不关心传输
│   ├── catalog.py    目录与 A2UI 处理器（SDK 的 A2uiRequestProcessor）
│   ├── macros.py     宏：TodayOverview() / SleepReport() / StepsGoal()
│   ├── data.py       主机数据根：/health、/today
│   ├── health.py     健康记录模型：合并、归一、进度、摘要
│   ├── ui.py         Canvas（两面镜子）+ Drawing（读取模型输出）
│   ├── skills.py     系统提示词组装（prompts/*.md + SDK 的 prompt_snippet）
│   ├── inbound.py    读取渲染器消息（v1.0 action/error/元数据）
│   └── tools/        工具契约（TOOLS）+ 执行（run_tool）
└── doors/         传输
    ├── http.py       FastAPI：/api/chat (SSE)、/api/meta、/api/catalog、/api/session…
    ├── turn.py       一回合的代理循环：流式 → 校验 → 工具 → 修正
    ├── settings.py   模型默认值、回合上限
    └── guard.py      服务器自带 Key 的限流
```

## 一回合发生了什么

1. 渲染器把按压/输入、数据模型、能力、表面清单发给 `/api/chat`；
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
