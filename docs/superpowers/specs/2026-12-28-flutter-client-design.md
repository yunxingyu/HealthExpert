# 设计：HealthExpert Flutter 客户端

日期：2026-12-28 · 状态：待批准

## 意图与为什么

HealthExpert 目前只有一个 React 客户端（`apps/web`）。[architecture.md](../../architecture.md)
明确列出「没有 Flutter 客户端」是相对上游 travel-a2ui 的已知差距。本设计补上它：

一个原生 Flutter 客户端（Windows 桌面优先，代码保持 Android/iOS 可移植），
连同一个 Dart 渲染器包，让**同一台服务器、同一份 catalog、同一个模型输出**
在 Flutter 上渲染。服务器零改动。脚本模式保证无 DeepSeek Key 也能完整演示。

## 目标 / 非目标 / 反目标

### 目标

- `renderers/flutter/`：Dart 包，从同一个 `catalogs/a2ui-health/catalog.json`
  加载 catalog，实现 4 个健康组件 + `equals` 函数 + 健康主题，带测试。
- `apps/flutter/`：完整客户端——Key 门（含脚本模式）、对话、home 面板、
  inline 表面、SSE 回合循环、`resume.health` 往返、capabilities 与数据模型
  上报。行为镜像 `apps/web`（[useAgent.ts](../../../apps/web/src/useAgent.ts) 的
  回合状态机 + [api.ts](../../../apps/web/src/api.ts) 的传输契约）。
- 服务器**零改动**；`flutter analyze` 与测试干净，接入根 `npm run check`。

### 非目标（首版不做）

- Flutter web（需要 CORS 与服务器改动；原生 App 无此问题）。
- Wire 视图、组件目录页、模型选择器——web 已有的开发工具页，Flutter 客户端
  保持精简（用 `/api/meta` 的默认模型）。
- iOS/macOS 平台脚手架验证（生成目录保证可移植即可，本机只验 Windows）。
- 语音、离线、健康记录服务端之外的功能。

### 反目标（什么算失败）

- **不重写协议逻辑**：v1.0 消息处理、绑定求值、表达式、校验必须来自
  `a2ui_core`（AGENTS.md「官方 SDK」）。
- **不复制服务器职责**：客户端不替模型改界面、不自己算健康数据——纯渲染器。
- **不出现画不出的组件**：`createHealthCatalog` 对 catalog 里每个组件要么取
  SDK 基本实现、要么取健康 builder，缺一个就抛错——与 React 版同一约定
  （[catalog.ts](../../../renderers/react/src/catalog.ts) 的
  "the one mistake a catalog must not make"）。

## 约束

- **Dart SDK 版本**：`a2ui_core` ^0.12.0 + `a2ui_flutter` ^0.8.0（pub.dev
  最新，2026-12-22 发布），要求 Flutter ≥ 3.47 / Dart ≥ 3.13。本机
  Flutter 3.52.0-master（Dart 3.15）满足。二者来自
  [a2ui-project/a2ui](https://github.com/a2ui-project/a2ui)，官方支持
  协议 v1.0（`createSurface` / `updateComponents` / `updateDataModel` /
  `deleteSurface`，动作/错误回流，能力上报）。
- 服务器、catalog、提示词、脚本模型一律不动；传输契约以
  [transport.md](../../transport.md) 为准。
- 「生成的文件不手改」规则不涉及 Flutter（skills 生成是服务器侧）。
- 界面与组件文案中文，与 web 一致（如 SleepSummary 的「睡得好 / 一般 / 睡得差」）。
- 目录：`apps/flutter/`、`renderers/flutter/`；Flutter 检查接入根
  `npm run check`，但 Flutter 缺席的机器跳过并提示、不阻塞。

## 方案

在对话中已选定（用户确认「A」）。

- **A（选定）：官方 Dart SDK（a2ui_core + a2ui_flutter）**，与 Web 侧完全
  同构：`MessageProcessor` 持有表面、`ComponentImplementation` 注册组件、
  `A2uiSurface` 渲染。14 个标准组件 SDK 自带 Flutter 实现（已核源码：
  `BasicComponents.all` 覆盖 Text/Image/Icon/Row/Column/List/Card/Divider/
  Button/TextField/CheckBox/ChoicePicker/Slider/DateTimeInput 及更多）；
  健康组件只写 4 个 builder。协议处理全是 SDK 的。
- **B（排除）**：移植上游 travel-a2ui 旧 GenUI 客户端——官方已废弃
  （pub.dev 上被本方案两包取代），说 v0.8/0.9 协议，与本项目 v1.0 传输
  不匹配，移植等于重写协议层。
- **C（排除）**：手写 Dart 协议层——违反 AGENTS.md「不要自己重写协议逻辑」，
  重造绑定求值、表达式、校验，工作量数倍而只换来 bug。

## 怎么建

### 1. `renderers/flutter/` —— Dart 包 `health_expert_renderer`

镜像 [renderers/react](../../../renderers/react/) 的分层（catalog 加载、
组件、函数、主题各一文件）：

- **catalog**：`createHealthCatalog(catalogJson)`。`Catalog.fromJson` 读
  schemas；逐组件按名合并——SDK 基本目录有的用 SDK 实现，否则查健康
  builder 表（`MetricCard`、`GoalProgress`、`AdviceCard`、`SleepSummary`），
  缺则抛错。函数同理：SDK 基本函数（已核：**不含 `equals`**，需自带）+
  本包 `equals`。用 SDK 的 `Catalog.derive`（`addComponents`/`addFunctions`）
  或等价的按名合并完成。
- **4 个健康组件**：`ComponentImplementation(name, schema, builder)`，
  builder 读 `ComponentProps`（绑定已被 SDK 解析为值，action 已是回调）。
  视觉对齐 [health.tsx](../../../renderers/react/src/components/health.tsx) +
  [styles.css](../../../renderers/react/src/styles.css) 的 token：
  - 未到的绑定值显示「—」；
  - GoalProgress 比例 = min(1, current/target)；
  - AdviceCard 按 tag（运动/睡眠/饮食/饮水/其他）选图标与配色；
  - SleepSummary 的 quality 映射中文标签。
- **`equals` 函数**：与 [functions.ts](../../../renderers/react/src/functions.ts)
  同语义——两值按文本比较，任一为空返回 false。
- **主题**：`HealthTheme`，Material 3 `ColorScheme` 从 `--he-*` token 映射
  （paper `#f2f7f4`、surface、ink `#0c2418`、accent `#1e8e5a`、
  positive/caution/critical，light + dark），App 与组件共用。
- **测试**（`test/`）：按 JS 先例以仓库根相对路径读
  `catalogs/a2ui-health/examples/*.json`（工作示例是源，4 个文件）经
  `MessageProcessor` 逐条进消息 → pump 每个表面 → 断言关键文案/widget
  出现；组件级 widget 测试（「—」、进度比例、图标映射、质量标签）+
  `equals` 单元测试。`flutter analyze` 干净。

### 2. `apps/flutter/` —— Flutter App `health_expert_app`

分层镜像 `apps/web/src`：

- `lib/api.dart`：传输契约类型（Meta、ChatEvent 各事件、ChatRequest）+
  `loadMeta` / `chat` SSE 生成器（`http` 包，`StreamedResponse` 按行拆
  `data:` 帧，同 api.ts：不抛，失败转 `error` 事件，坏帧丢弃）。
- `lib/surfaces.dart`：一个 Dart `MessageProcessor`（`defaultVersion: v1_0`，
  `unifiedOutbound: true`）。`apply()` 逐条处理消息；`metadata()` =
  `getRendererCapabilities({versions: ['1.0']})` +
  `getRendererDataModel('1.0')`；`ids()`；按压经 `outboundListener` 收
  v1.0 action 消息 → 转成新一轮请求的 `a2ui` 数组；被拒消息进 `rejected`。
- `lib/agent.dart`：回合状态机，镜像 useAgent.ts 的逐事件处理
  （`session`/`text`/`ui`/`tool`/`tool_result`/`usage`/`health`/`resume`/
  `retry`/`error`/`done`）。请求带 `sessionId`、`apiKey`、`model`、`a2ui`
  （按压回合）、`metadata`、`surfaces`、`client.today`、`resume.health`。
  回合进行中忽略新的发送。
- UI：
  - `KeyGatePage`：`meta.keyProvided` 时跳过；表单或「脚本模式」
    （key=`scripted`），key 存 `shared_preferences`；
  - `ChatPage`：顶部 home 表面（服务器对 `STANDING_SURFACES=("home",)`
    下发 `createSurface`，客户端只是渲染它），下方对话流（文字 + inline
    表面卡片），底部输入框与重置按钮；
  - 文字渲染用 `A2uiMarkdown` + `flutter_markdown_plus`（Text 组件是
    Markdown）；表面用 `A2uiSurface`；内联卡片保持可交互（镜像 web：web 的
    `SurfaceView` 默认 `interactive=true`，结束的回合仍可按压——快速记录
    按钮正靠这个路径）。
- **平台**：`flutter create` 带 `windows,android`（`ios,macos,linux` 目录
  一并生成保可移植，本机只验证 Windows）。
- **依赖**：`a2ui_core`、`a2ui_flutter`、`http`、`shared_preferences`、
  `flutter_markdown_plus`、`url_launcher`（SDK 的 openUrl 需要）；dev：
  `flutter_test`、`flutter_lints`。
- **测试**：widget 测试覆盖 Key 门、聊天布局；回合状态机用可注入的假
  chat 流测事件处理。**不依赖运行中的服务器**。

### 3. catalog 供给（我的决定）

仓库根的 `catalogs/a2ui-health/catalog.json` 在 Dart 包目录之外，而 pub 包与
Flutter App 只能引用自己目录内的资源。三种走法里：

- 运行时相对路径读仓库根——打包后静默失效；
- **同步副本 + 漂移检查（选定）**——`scripts/sync_flutter_catalog.py` 把
  catalog.json 复制成 `renderers/flutter/assets/catalog.json`（生成的副本，
  不手改；仓库根仍是唯一源），`--check` 模式比对、漂移即失败。这正是本仓库
  已有的 `build_skills.py` 模式，`npm run check` 拦住漂移的规矩不变。渲染器
  包在 pubspec 声明该 asset，经 `rootBundle` 加载（包内加载，App 只调包的
  加载函数，不直接碰路径）；测试同样走 rootBundle（flutter_test 可加载
  包 asset）；
- 运行时拉 `/api/catalog`——启动依赖服务器，且与 web 客户端的构建期打包
  不一致，排除。

测试用的 `catalogs/a2ui-health/examples/*.json` 只被测试读、不打包，按
JS 测试的现有先例（`renderers/react/test` 的 `resolve(__dirname,
'../../../catalogs/...')`）用仓库根相对路径读——仅在仓库内跑，这是测试
的本性，与发布无关。

### 4. 工程接线

- `scripts/sync_flutter_catalog.py`：`--check` 模式接入 `npm run check`
  （`check:flutter-catalog`），镜像 `build_skills.py` 的漂移拦截。
- `scripts/flutter.sh`：`flutter pub get` → `analyze` → `test`（renderers/
  flutter 与 apps/flutter 各一遍）；Flutter 未安装时警告并退出 0。
- 根 `package.json`：`check:flutter` 与 `check:flutter-catalog` 指向对应脚本，
  `check` 串联 `check:skills` + `check:flutter-catalog` + `check:flutter`。
- AGENTS.md：运行/测试表加 Flutter 行；「动手前要知道」补 Flutter 客户端
  一节（官方 Dart SDK、两目录、脚本模式、Flutter 缺席时 check 跳过）。
- docs/architecture.md：三角色图加 Flutter 客户端；「与 travel-a2ui 的
  差异」删掉「没有 Flutter 客户端」条。
- quickstart.sh 不动。

### 5. 服务器改动

**无。** 传输层本就渲染器中立。若实现中暴露服务器对非 React 渲染器不中立
的地方，那是服务器 bug，单独修，不在本设计内。

## 留给构建者的

- Dart 文件的具体划分与命名（上述模块边界是骨架，保持镜像 apps/web 的
  分层即可）。
- 健康组件 widget 的具体布局细节（对齐 React 版与 token，微调自定）。
- 具体测试用例清单与断言。
- Windows/Android 脚手架细节（图标、应用名等）。
