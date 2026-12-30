# 传输协议

`/api/chat` 是 SSE 流；其余是普通 JSON。渲染器 → 代理方向是 A2UI v1.0 的
消息（action / error + 元数据），代理 → 渲染器方向是 A2UI v1.0 的
createSurface / updateComponents / updateDataModel / deleteSurface。

`/api/chat`、`GET /api/session`、`POST /api/session/reset` 需要请求头
`Authorization: Bearer <JWT>`（JWT 来自 `/api/auth/login` 或
`/api/auth/register`）。`/api/meta`、`/api/catalog`、`/api/express`、
`/api/healthz` 保持公开。错误响应通常为 JSON `{"detail": …}`（字段校验 422 为
FastAPI 的 `detail` 列表）；例外：`/api/express` 解编译失败 422 与未匹配的 API
路径 404 使用 `{"error": …}`。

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

请求头：`Authorization: Bearer <JWT>`。会话首次被访问时绑定当前用户；之后
其他用户携带同一 `sessionId` 请求 `/api/chat`、`GET /api/session` 或
`POST /api/session/reset` 返回 403
`{"detail": "This session belongs to another user"}`。缺少 `apiKey` 且服务器
未配置有效的 `DEEPSEEK_API_KEY`（空白视为未配置）时返回 400；服务器共享 Key
超出限流返回 429。这些都不是 401，不会触发客户端登出。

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

公开（无需 token）：

- `GET /api/meta` — 客户端自配置（模型列表、opener、catalogId…），并包含
  `membershipLevels`：`[{code, label, rank, description}]`，即 `free` /
  `plus` / `premium` 三档（`no-store`）
- `GET /api/catalog` — 完整 catalog.json
- `POST /api/express` — 一组消息解编译为 Express（Wire 视图）
- `GET /api/healthz` — 存活与持有会话数

需登录（`Authorization: Bearer`）：

- `GET /api/session?sessionId=` — 返回 `{health, turns}`；缺失 `sessionId` 400；
  会话不存在返回 `{health: {}, turns: 0}`；属于其他用户 403
- `POST /api/session/reset` — body `{sessionId}`；缺失 400；属于其他用户 403；
  成功 `{ok: true}`
- `POST /api/chat` — 见上

### 账号与会员（`/api/auth`）

`TokenResponse` = `{access_token, token_type: "bearer", user}`；
`UserResponse` = `{id, username, display_name, email, role, membership_level,
is_active, created_at, last_login_at}`（不含密码哈希）。

| 方法与路径 | 鉴权 | 请求体 | 成功 | 错误 |
| --- | --- | --- | --- | --- |
| `POST /api/auth/register` | 公开 | `{username, password, display_name?}` | 201 `TokenResponse`（注册即登录；角色 `user`、等级 `free`） | 400 用户名为空或密码不合规（至少 6 位、最多 72 字节）；409 用户名已存在；422 字段校验失败；429 同一来源地址每小时注册次数超限（默认 30，`REGISTER_PER_HOUR` 可调） |
| `POST /api/auth/login` | 公开 | `{username, password}` | 200 `TokenResponse` | 401 `Invalid credentials`；403 `Account deleted` / `Account disabled`；429 同一用户名 5 分钟内失败 10 次 |
| `GET /api/auth/me` | Bearer | — | 200 `UserResponse` | 401 |
| `PATCH /api/auth/me/membership` | Bearer | `{membership_level}` | 200 更新后的 `UserResponse`（任何登录用户可把自己的等级切到任一合法等级） | 422 未知等级 |

### 用户管理（`/api/users`，仅 admin）

所有路由要求 `Authorization: Bearer` 且当前用户角色为 `admin`：未登录或
token 无效 401，非管理员 403 `Admin access required`。

| 方法与路径 | 请求体 | 成功 | 错误 |
| --- | --- | --- | --- |
| `GET /api/users` | — | 200 未删除用户列表（按 `created_at`、`username` 升序） | 401 / 403 |
| `POST /api/users` | `{username, password, display_name?, email?, role?, membership_level?, is_active?}`（`role` 默认 `user`，`membership_level` 默认 `free`） | 201 `UserResponse` | 400 用户名不合规或密码不合规；409 用户名已存在；422 字段/等级非法 |
| `PATCH /api/users/{id}` | 任意子集 `{display_name, email, password, role, membership_level, is_active}` | 200 `UserResponse` | 404 用户不存在或已删除；422 等级/角色非法；400 违反管理员不变量 |
| `DELETE /api/users/{id}` | — | 204（软删除：写 `deleted_at` 并禁用） | 404 用户不存在或已删除；400 删除自己或最后一个可用管理员 |

管理员不变量：不能取消自己的管理员角色、不能禁用或删除自己、不能把最后一个
可用管理员降级/禁用/删除（均 400）。已禁用或已删除的管理员不算可用管理员。

### 401 行为

受保护端点缺少 `Authorization` 头（或不是 `Bearer` 方案）时，
`OAuth2PasswordBearer` 返回 401 `{"detail": "Not authenticated"}`；token 无效、
过期、解码失败，或 token 所属用户已被禁用/软删除，返回 401
`{"detail": "Could not validate credentials"}`。两者均带响应头
`WWW-Authenticate: Bearer`。客户端收到 401 应清除本地登录态并回到登录页：

- Web：axios 拦截器（`api/client.ts`）与 `api.ts` 的 `authorizedFetch` 在
  任何带 token 的请求收到 401 时登出并跳转 `/login`（登录/注册接口自身的
  401 除外）。
- Flutter：对话流的 401 不产出普通 `error` 事件，而是产出
  `AuthExpiredEvent`，由 `Agent` 回调清登录态回到登录页；启动时 `fetchMe`
  只在 401/403 时清除 token，网络故障保留 token。
