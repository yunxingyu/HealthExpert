# 传输协议

`/api/chat` 是 SSE 流；其余是普通 JSON。渲染器 → 代理方向是 A2UI v1.0 的
消息（action / error + 元数据），代理 → 渲染器方向是 A2UI v1.0 的
createSurface / updateComponents / updateDataModel / deleteSurface。

## 请求（POST /api/chat）

```json
{
  "sessionId": "s-…",
  "apiKey": "sk-… | scripted",
  "message": "我今天走了 8432 步",
  "surface": "inline",
  "model": "deepseek-chat",
  "a2ui": [{"version": "1.0", "action": {"name": "quickLog", "surfaceId": "…", "context": {…}}}],
  "metadata": {
    "a2uiRendererCapabilities": {…},
    "a2uiRendererDataModel": {…}
  },
  "surfaces": ["inline-1", "home"],
  "client": {"today": "2026-12-28"},
  "resume": {"health": {…}}
}
```

`apiKey` 只随本次请求使用，服务器不保存。`scripted` 选中脚本模型。
`resume.health` 是客户端带回的健康记录，让任何实例都能接上对话。

## 事件（SSE，每行 `data: {…}`）

| type          | 内容                                                    |
| ------------- | ------------------------------------------------------- |
| `session`     | `{sessionId}` 会话 id                                    |
| `warning`     | 渲染器消息没读懂的说明                                   |
| `ui`          | `{surfaceId, messages, done}` 一组 A2UI v1.0 消息         |
| `text`        | `{delta, round}` 文字增量，round 是工具轮次               |
| `retry`       | `{reason}` 模型正在重写被拒绝的块                        |
| `ui_error`    | `{message, express}` 被拒绝的块及原因                    |
| `tool`        | `{name, input, status}` 工具开始执行                     |
| `tool_result` | `{name, result, isError}` 工具结果                       |
| `usage`       | `{inputTokens, outputTokens, cacheReadTokens, …}` 用量   |
| `health`      | `{health}` 最新健康记录                                  |
| `resume`      | `{health}` 回合收据，客户端带回给下一回合                |
| `error`       | `{message, retryable}`                                   |
| `done`        | `{stopReason}` 回合结束                                  |
| `timing`      | `{ms}` 各阶段耗时                                        |

## 主机快动作

`quickLog` 按压携带 `{kind, value, unit}`，主机直接写记录、下发数据并结束
回合——不经过模型。这是"按一下就有反应"的路径；模型是其余一切的主人。

## 其他端点

- `GET /api/meta` — 客户端自配置（模型列表、opener、catalogId…）
- `GET /api/catalog` — 完整 catalog.json
- `POST /api/express` — 一组消息解编译为 Express（Wire 视图）
- `GET /api/session?sessionId=` / `POST /api/session/reset`
- `GET /api/healthz` — 存活与持有会话数
