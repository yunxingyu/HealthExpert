# HealthExpert Flutter 客户端实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 一个原生 Flutter 客户端（Windows 桌面优先）+ Dart 渲染器包，让同一台服务器、同一份 catalog、同一个模型输出在 Flutter 上渲染。

**Architecture:** 渲染器包 `renderers/flutter` 从同步的 catalog 副本构建 A2UI v1.0 catalog（SDK 基本组件 + 4 个健康组件 + `equals`）；App `apps/flutter` 复用 `a2ui_core` 的 `MessageProcessor` 持表面、`A2uiSurface` 渲染，经 SSE 与现有服务器对话——服务器零改动。

**Tech Stack:** Flutter ≥3.47 / Dart ≥3.13（本机 3.52.0-master / 3.15）；`a2ui_core` ^0.12.0、`a2ui_flutter` ^0.8.0、`http`、`shared_preferences`、`flutter_markdown_plus`、`url_launcher`。

**Spec:** [docs/superpowers/specs/2026-12-28-flutter-client-design.md](../specs/2026-12-28-flutter-client-design.md) — 计划从 spec 论证，执行者两份都要读。

## Global Constraints

- 依赖版本：`a2ui_core` ^0.12.0、`a2ui_flutter` ^0.8.0（pub.dev 最新）；`flutter_markdown_plus` ^2.0.2；`http` ^1.2.0；`shared_preferences` ^2.3.0；`url_launcher` ^6.3.0。
- 服务器、`catalogs/` 根目录、提示词、脚本模型**零改动**；`catalogs/a2ui-health/catalog.json` 是唯一源。
- 生成的副本不手改：`renderers/flutter/assets/catalog.json` 只由 `scripts/sync_flutter_catalog.py` 写。
- 不重写协议逻辑：v1.0 消息处理、绑定求值、表达式、校验全部来自 `a2ui_core`。
- 界面与组件文案中文，与 web 一致；未到的绑定值显示「—」（en-dash）。
- 传输契约以 `docs/transport.md` 为准；SSE 解析语义与 `apps/web/src/api.ts` 相同（不抛、错误转 `error` 事件、坏帧丢弃）。
- 新 Dart 代码 `flutter analyze` 零 issue；`flutter test` 全绿；本机验证平台只有 Windows 桌面。
- 服务器 Origin 可注入：`String.fromEnvironment('HEALTH_SERVER', defaultValue: 'http://127.0.0.1:8080')`。

## Review Focus

- **绑定值未到（表面先于数据渲染）**：必须显示「—」而不是崩溃或空卡片。→ Task 5 组件测试 + Task 6 examples 测试（先断言「—」、再喂数据断言数值）。
- **catalog 漂移**：catalog.json 新增组件而 Flutter 画不出 → `createHealthCatalog` 抛错并点名组件（Task 6）；assets 副本与根目录不一致 → `npm run check` 失败（Task 1）。
- **SSE 帧跨网络分块**：帧可能被 TCP 拆成任意片段、可能夹坏 JSON 行——解析器必须缓冲拼接、丢坏行不丢流。→ Task 8 分块与坏行测试。
- **Markdown 标题**：catalog 的 Text 是 Markdown（`### 睡眠报告`），必须渲染为标题而非字面 `###`。→ Task 6 examples 断言标题文字。
- **按压回合与 resume 往返**：按压的 action 消息完整（name/surfaceId/sourceComponentId/context/timestamp）；流式期间的按压/输入被忽略（同 web 的 busy 守卫）；每回合请求携带最新 `resume.health`。→ Task 10 测试。

---

### Task 1: catalog 同步脚本与 check 接线

**Files:**
- Create: `scripts/sync_flutter_catalog.py`
- Modify: `package.json`

**Interfaces:**
- Produces: `python scripts/sync_flutter_catalog.py`（复制，创建缺失目录）；`python scripts/sync_flutter_catalog.py --check`（漂移时 exit 1 并指名文件）；npm script `check:flutter-catalog`。复制目标 `renderers/flutter/assets/catalog.json`（Task 2 依赖此文件存在）。

- [ ] **Step 1: 写同步脚本**

`scripts/sync_flutter_catalog.py`：源 `catalogs/a2ui-health/catalog.json`（路径相对脚本所在仓库根，用 `Path(__file__).parent.parent` 定位，不依赖 CWD）；目标 `renderers/flutter/assets/catalog.json`，字节一致复制（utf-8，保留行尾），自动建目录。无 `--check` 时执行复制并打印一行 `synced catalogs/a2ui-health/catalog.json -> renderers/flutter/assets/catalog.json`；有 `--check` 时：目标不存在或字节不同 → 打印 `catalog drift: <path> is stale, run scripts/sync_flutter_catalog.py` 到 stderr 并 `sys.exit(1)`；一致则退出 0。

- [ ] **Step 2: 运行复制并验证一致**

Run: `python scripts/sync_flutter_catalog.py && python scripts/sync_flutter_catalog.py --check`
Expected: 第一行打印 synced 路径；第二行退出码 0、无输出。

- [ ] **Step 3: 验证漂移被拦**

Run: `printf 'x' >> renderers/flutter/assets/catalog.json && python scripts/sync_flutter_catalog.py --check; echo "exit=$?"`
Expected: stderr 打 `catalog drift: ... is stale ...`、`exit=1`。随后 `python scripts/sync_flutter_catalog.py` 恢复并再次 `--check` 退出 0。

- [ ] **Step 4: 接入 npm check**

`package.json` 的 `scripts` 加：
```json
"check:flutter-catalog": "sh -c 'PY=.venv/Scripts/python.exe; [ -x \"$PY\" ] || PY=python; \"$PY\" scripts/sync_flutter_catalog.py --check'",
"check": "npm run check:skills && npm run check:flutter-catalog"
```
（`check:flutter` 由 Task 12 追加。）

- [ ] **Step 5: 验证并提交**

Run: `npm run check`
Expected: skills 检查与 flutter-catalog 检查都通过。

```bash
git add scripts/sync_flutter_catalog.py package.json
git commit -m "feat: sync health catalog into the Flutter renderer with drift check"
```

---

### Task 2: renderers/flutter 包脚手架与 catalog asset 加载

**Files:**
- Create: `renderers/flutter/`（`flutter create --template=package --project-name health_expert_renderer renderers/flutter` 生成后修改）
- Modify: `renderers/flutter/pubspec.yaml`、`renderers/flutter/lib/health_expert_renderer.dart`
- Test: `renderers/flutter/test/catalog_asset_test.dart`（删除模板的 `health_expert_renderer_test.dart`）

**Interfaces:**
- Consumes: Task 1 的 assets 副本。
- Produces: 包名 `health_expert_renderer`；asset `assets/catalog.json`；导出枢纽 `lib/health_expert_renderer.dart`（Task 3–6 逐步 `export 'src/…'`）。

- [ ] **Step 1: 写失败测试**

`renderers/flutter/test/catalog_asset_test.dart`：
```dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled catalog asset parses as the health catalog', () async {
    final String json = await rootBundle.loadString('assets/catalog.json');
    final Map<String, Object?> doc =
        jsonDecode(json) as Map<String, Object?>;
    expect(doc['catalogId'],
        'https://health-expert.dev/catalogs/a2ui-health/catalog.json');
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd renderers/flutter && flutter test`
Expected: FAIL（asset 未声明，无法加载）。

- [ ] **Step 3: 生成脚手架并配置 pubspec**

Run: `flutter create --template=package --project-name health_expert_renderer renderers/flutter`
然后 `pubspec.yaml`：
```yaml
name: health_expert_renderer
description: The health catalog for the A2UI Flutter renderer: four health components, the equals function, and the theme.
environment:
  sdk: '>=3.13.0 <4.0.0'
  flutter: '>=3.47.0'
dependencies:
  flutter: {sdk: flutter}
  a2ui_core: ^0.12.0
  a2ui_flutter: ^0.8.0
  url_launcher: ^6.3.0
dev_dependencies:
  flutter_test: {sdk: flutter}
  flutter_lints: ^6.0.0
flutter:
  assets:
    - assets/catalog.json
```
`lib/health_expert_renderer.dart` 清空为一行说明注释（导出在后续任务加）。

- [ ] **Step 4: 同步 asset、装依赖、跑测试**

Run: `python scripts/sync_flutter_catalog.py && cd renderers/flutter && flutter pub get && flutter test`
Expected: PASS。

- [ ] **Step 5: analyze 与提交**

Run: `cd renderers/flutter && flutter analyze`
Expected: No issues found。

```bash
git add renderers/flutter
git commit -m "feat: scaffold the Flutter renderer package with the bundled health catalog"
```

---

### Task 3: HealthTheme 与 HealthColors（token → Material）

**Files:**
- Create: `renderers/flutter/lib/src/theme.dart`
- Modify: `renderers/flutter/lib/health_expert_renderer.dart`（`export 'src/theme.dart';`）
- Test: `renderers/flutter/test/theme_test.dart`

**Interfaces:**
- Produces: `class HealthColors`（静态 `Color` 常量）+ `class HealthTheme`（`static ThemeData light`、`static ThemeData dark`，Material 3，`ColorScheme(brightness:, primary: accent, secondary: accentStrong, surface: surface, onSurface: ink, error: critical, …)`）。App（Task 11）与组件（Task 5）共用。

- [ ] **Step 1: 写失败测试**

`test/theme_test.dart` 断言 token 与 CSS 逐值一致（`renderers/react/src/styles.css` 是源）：
```dart
test('light tokens match the health CSS', () {
  expect(HealthColors.accent, const Color(0xFF1E8E5A));
  expect(HealthColors.ink, const Color(0xFF0C2418));
  expect(HealthColors.paper, const Color(0xFFF2F7F4));
  expect(HealthColors.critical, const Color(0xFFC4362B));
});
test('dark tokens match the health CSS dark block', () {
  expect(HealthColors.accentDark, const Color(0xFF5EC992));
  expect(HealthColors.inkDark, const Color(0xFFE6F2EA));
  expect(HealthColors.paperDark, const Color(0xFF081410));
  expect(HealthColors.cautionDark, const Color(0xFFF2B54D));
});
test('theme brightness and primary', () {
  expect(HealthTheme.light.brightness, Brightness.light);
  expect(HealthTheme.light.colorScheme.primary, HealthColors.accent);
  expect(HealthTheme.dark.brightness, Brightness.dark);
});
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd renderers/flutter && flutter test test/theme_test.dart`
Expected: FAIL（类不存在）。

- [ ] **Step 3: 实现 `src/theme.dart`**

`HealthColors` 全部常量（light 值直接命名，dark 值加 `Dark` 后缀）：paper `#f2f7f4`、surface `#ffffff`、surface2 `#e9f2ec`、surface3 `#dce9e0`、ink `#0c2418`、inkMuted `#46604f`、inkFaint `#7d9284`、line `#dde9e1`、lineStrong `#c2d4c8`、accent `#1e8e5a`、accentStrong `#156b43`、accentSoft `#e2f3ea`、positive `#1e8e5a`、positiveSoft `#e2f3ea`、caution `#a96300`、cautionSoft `#fff1d6`、critical `#c4362b`、criticalSoft `#fdebe9`、warm `#ff8a3d`、warmSoft `#fff0e5`；dark：paper `#081410`、surface `#0e1f17`、surface2 `#14291f`、surface3 `#1b3529`、ink `#e6f2ea`、inkMuted `#9db8a6`、inkFaint `#68806f`、line `#1f382c`、lineStrong `#2e4d3d`、accent `#5ec992`、accentStrong `#8adcb0`、accentSoft `#123525`、positive `#5ec992`、positiveSoft `#0f2c22`、caution `#f2b54d`、cautionSoft `#33260c`、critical `#ff7e71`、criticalSoft `#3a1714`、warm `#ffa463`、warmSoft `#3a2212`；advice 标签色（两模式共用）：adviceSleep `#7c6cf0`、adviceWater `#2f9ad1`。`HealthTheme.light/dark` 用上述值建 `ThemeData(useMaterial3: true, colorScheme: ...)`。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd renderers/flutter && flutter test test/theme_test.dart && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add renderers/flutter/lib/src/theme.dart renderers/flutter/lib/health_expert_renderer.dart renderers/flutter/test/theme_test.dart
git commit -m "feat: health theme as Flutter colors and Material themes"
```

---

### Task 4: equals 函数

**Files:**
- Create: `renderers/flutter/lib/src/functions.dart`
- Modify: `renderers/flutter/lib/health_expert_renderer.dart`
- Test: `renderers/flutter/test/functions_test.dart`

**Interfaces:**
- Produces: `class EqualsFunction extends FunctionImplementation`（`name: 'equals'`，`argumentSchema` 来自 catalog.json 的 `functions.equals`，`returnType: A2uiReturnType.boolean`；`Object? execute(Map<String, dynamic> args, DataContext context, [CancellationSignal? signal])`）。Task 6 消费。

- [ ] **Step 1: 写失败测试**

`test/functions_test.dart`（构造 `EqualsFunction`，用 SDK 提供的最小 `DataContext` 调用 `execute`）：
```dart
test('equals compares as text', () {
  Object? run(Object? a, Object? b) => fn.execute({'a': a, 'b': b}, context);
  expect(run('5', '5'), true);
  expect(run('5', 5), true);
  expect(run('5', '6'), false);
});
test('equals is false when either side is empty', () {
  expect(run('', ''), false);
  expect(run(null, 'x'), false);
  expect(run('x', null), false);
  expect(run(null, null), false);
});
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd renderers/flutter && flutter test test/functions_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `src/functions.dart`**

语义与 `renderers/react/src/functions.ts` 相同：任一侧为 null/空串 → false；否则 `String(a) == String(b)`。argumentSchema 取 `Catalog.fromJson(jsonDecode(catalogJson)).functions['equals']` 的定义（Task 6 组装时传入，构造器收 schema 参数）。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd renderers/flutter && flutter test test/functions_test.dart && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add renderers/flutter/lib/src/functions.dart renderers/flutter/lib/health_expert_renderer.dart renderers/flutter/test/functions_test.dart
git commit -m "feat: renderer-side equals function for the health catalog"
```

---

### Task 5: 四个健康组件 + HEALTH_VIEWS 适配表

**Files:**
- Create: `renderers/flutter/lib/src/components/health.dart`
- Modify: `renderers/flutter/lib/health_expert_renderer.dart`
- Test: `renderers/flutter/test/components_test.dart`

**Interfaces:**
- Produces（Task 6 消费）：
  - `Widget HealthMetricCard({required String? label, required String? value, String? unit, String? delta})`
  - `Widget HealthGoalProgress({required String? label, required double? current, required double? target, String? unit})`
  - `Widget HealthAdviceCard({required String? title, required String? body, String? tag})`
  - `Widget HealthSleepSummary({String? bedtime, String? wakeup, String? duration, String? quality})`
  - `const Map<String, ComponentWidgetBuilder> healthViews` — 组件名 → 读 `ComponentProps` 的适配 builder（MetricCard 用 `asString`；GoalProgress 用 `asNumber`；其余 `asString`）。
- 视觉对齐 `renderers/react/src/components/health.tsx` + `styles.css`；颜色用 `HealthColors`（Task 3）。

- [ ] **Step 1: 写失败测试**

`test/components_test.dart`（widget 测试，pump 进 `MaterialApp`）：
```dart
testWidgets('MetricCard shows label, value, unit, and a dash when pending', (tester) async {
  await tester.pumpWidget(wrap(HealthMetricCard(label: '步数', value: '8432', unit: '步')));
  expect(find.text('步数'), findsOneWidget);
  expect(find.text('8432'), findsOneWidget);
  expect(find.text('步'), findsOneWidget);
  await tester.pumpWidget(wrap(HealthMetricCard(label: '步数', value: null)));
  expect(find.text('—'), findsOneWidget);
});
testWidgets('GoalProgress clamps the ratio', (tester) async {
  await tester.pumpWidget(wrap(HealthGoalProgress(label: '步数目标', current: 5000, target: 8000, unit: '步')));
  expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.625);
  await tester.pumpWidget(wrap(HealthGoalProgress(label: '步数目标', current: 9000, target: 8000)));
  expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 1.0);
  await tester.pumpWidget(wrap(HealthGoalProgress(label: '步数目标', current: null, target: 8000)));
  expect(find.text('—'), findsOneWidget);
});
testWidgets('AdviceCard maps tag to icon and colour', (tester) async {
  await tester.pumpWidget(wrap(HealthAdviceCard(title: '动起来', body: '走走', tag: '运动')));
  expect(find.byIcon(Icons.directions_run), findsOneWidget);
  await tester.pumpWidget(wrap(HealthAdviceCard(title: '动起来', body: '走走')));
  expect(find.byIcon(Icons.favorite), findsOneWidget);
});
testWidgets('SleepSummary maps quality labels and the duration suffix', (tester) async {
  await tester.pumpWidget(wrap(HealthSleepSummary(bedtime: '23:40', wakeup: '07:10', duration: '7.5', quality: 'good')));
  expect(find.text('23:40'), findsOneWidget);
  expect(find.text('7.5 小时'), findsOneWidget);
  expect(find.text('睡得好'), findsOneWidget);
});
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd renderers/flutter && flutter test test/components_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `src/components/health.dart`**

纯 Flutter widget（Column/Card/Row/LinearProgressIndicator/Icon），规则逐条对齐 React 版：pending（null）→ 「—」；GoalProgress ratio = `min(1, current/target)`，target ≤ 0 或 current null 时 0；duration 显示为 `'$duration 小时'`；quality 映射 good→「睡得好」、fair→「一般」、poor→「睡得差」、其余空；advice 图标 运动→`Icons.directions_run`、睡眠→`Icons.bedtime`、饮食→`Icons.restaurant`、饮水→`Icons.water_drop`、其余→`Icons.favorite`；advice 色 运动→warm、睡眠→adviceSleep、饮食→caution、饮水→adviceWater、其余→accent。`healthViews` 四个适配 builder 读 `ComponentProps` 后调用上述 widget。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd renderers/flutter && flutter test test/components_test.dart && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add renderers/flutter/lib/src/components renderers/flutter/lib/health_expert_renderer.dart renderers/flutter/test/components_test.dart
git commit -m "feat: the four health components as Flutter widgets"
```

---

### Task 6: createHealthCatalog + examples 渲染测试

**Files:**
- Create: `renderers/flutter/lib/src/catalog.dart`
- Modify: `renderers/flutter/lib/health_expert_renderer.dart`
- Test: `renderers/flutter/test/catalog_test.dart`、`renderers/flutter/test/examples_test.dart`

**Interfaces:**
- Consumes: Task 3/4/5；SDK 的 `BasicComponents.all`（`a2ui_flutter`）与 `BasicCatalog.v1_0(locale:, openUrl:)`（`a2ui_core`）。
- Produces:
  - `CatalogImplementation createHealthCatalog(String catalogJson)` — 抛 `StateError`（消息点名组件/函数名）当 doc 里有任何画不出/求不出值的名字。
  - `Future<CatalogImplementation> loadHealthCatalogBundle()` — `rootBundle.loadString('assets/catalog.json')` 后调用上式。
  - App（Task 9）消费这两个函数。

- [ ] **Step 1: 写失败测试**

`test/catalog_test.dart`：
```dart
test('every component and function in the catalog document resolves', () async {
  final doc = jsonDecode(await rootBundle.loadString('assets/catalog.json')) as Map<String, Object?>;
  final catalog = createHealthCatalog(jsonEncode(doc));
  for (final String name in (doc['components'] as Map).keys) {
    expect(catalog.components.containsKey(name), true, reason: name);
  }
  for (final String name in (doc['functions'] as Map).keys) {
    expect(catalog.functions.containsKey(name), true, reason: name);
  }
});
test('an uncovered component throws, naming it', () {
  expect(() => createHealthCatalog(craftDocWith(component: 'Nope')),
      throwsA(predicate((e) => '$e'.contains('Nope'))));
});
```
`craftDocWith` 是一个最小 catalog 文档（复制真实 doc 的 components/functions 后塞入未知名）。

`test/examples_test.dart`（四个 examples 是源；`File('../../catalogs/a2ui-health/examples/<f>.json')` 按 JS 测试先例读仓库根）：
```dart
Future<MessageProcessor<ComponentImplementation>> processed(String example) async {...}
// 逐文件：createHealthCatalog(jsonEncode(doc)) →
// MessageProcessor(catalogs: [catalog], defaultVersion: A2uiProtocolVersion.v1_0) →
// processMessagesWithErrors(file['messages']) → 返回 processor。

testWidgets('each example surface renders its key text', (tester) async {
  await tester.pumpWidget(wrapFor(await processed('20-sleep-report.json'), 'inline-1'));
  expect(find.text('睡眠报告'), findsOneWidget); // '### 睡眠报告' 经 Markdown 渲染
  expect(find.text('—'), findsWidgets);         // 数据未到，绑定显示「—」
});
testWidgets('updateDataModel fills the bindings', (tester) async {
  final processor = await processed('20-sleep-report.json');
  processor.processMessages([{ 'version': '1.0', 'updateDataModel': {
    'surfaceId': 'inline-1', 'path': '/', 'op': 'replace', 'value': {
      'health': {'bedtime': '23:40', 'wakeup': '07:10', 'sleepHours': '7.5', 'sleepQuality': 'good'} }}}]);
  await tester.pumpWidget(wrapFor(processor, 'inline-1'));
  expect(find.text('23:40'), findsOneWidget);
  expect(find.text('睡得好'), findsOneWidget);
});
```
同样对 `10-log-steps.json`（断言「记 5000 步」「步数」）、`30-goal-progress.json`（「今日目标」「步数目标」）、`40-home-overview.json`（「今日概览」「静息心率」）各一条。`wrapFor` = `MaterialApp` + `A2uiMarkdown`（Task 11 用的同一个 markdown builder）+ `A2uiSurface`。

- [ ] **Step 2: 跑测试确认失败**

Run: `cd renderers/flutter && flutter test test/catalog_test.dart test/examples_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `src/catalog.dart`**

按名合并：`Catalog.fromJson(jsonDecode(catalogJson))` 拿 doc schemas；逐组件——名在 `BasicComponents.all` 里 → `ComponentImplementation(name:, schema: doc 版 schema, allowedParents/allowedChildren: doc 版, builder: sdk 版 builder)`；名在 `healthViews`（Task 5）→ `ComponentImplementation(name:, schema: doc 版, builder: 适配 builder)`；都没有 → 抛错。逐函数——`BasicCatalog.v1_0(locale: 'zh-CN', openUrl: launchUrl).functions` 里有的取 SDK 版（schema 用 doc 版），`equals` 用 `EqualsFunction`（Task 4，传 doc schema），都没有 → 抛错。组装 `CatalogImplementation(id: doc catalogId, components:, functions:, title/description/protocolVersion/instructions/definitions: doc 的)`。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd renderers/flutter && flutter test && flutter analyze`
Expected: 全部 PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add renderers/flutter/lib/src/catalog.dart renderers/flutter/lib/health_expert_renderer.dart renderers/flutter/test/catalog_test.dart renderers/flutter/test/examples_test.dart
git commit -m "feat: assemble the health catalog from SDK basics and Flutter health views"
```

---

### Task 7: apps/flutter 脚手架

**Files:**
- Create: `apps/flutter/`（flutter create 生成后修改）
- Modify: `apps/flutter/pubspec.yaml`、`apps/flutter/lib/main.dart`
- Test: `apps/flutter/test/smoke_test.dart`（替换模板的 `widget_test.dart`）

**Interfaces:**
- Consumes: Task 2 的包（path 依赖）。
- Produces: App 包 `health_expert_app`；`lib/main.dart` 入口（Task 11 接真 UI）。

- [ ] **Step 1: 生成脚手架**

Run: `flutter create --platforms windows,android --project-name health_expert_app apps/flutter`

- [ ] **Step 2: 写失败测试**

`test/smoke_test.dart`：
```dart
testWidgets('the app builds', (tester) async {
  await tester.pumpWidget(const HealthExpertRoot(title: 'HealthExpert'));
  expect(find.text('HealthExpert'), findsOneWidget);
});
```
`main.dart` 临时含 `class HealthExpertRoot`（MaterialApp 带一个 AppBar 标题），Task 11 替换为真入口。

- [ ] **Step 3: 配置 pubspec 与最小入口**

`pubspec.yaml`：
```yaml
name: health_expert_app
environment:
  sdk: '>=3.13.0 <4.0.0'
dependencies:
  flutter: {sdk: flutter}
  a2ui_core: ^0.12.0
  a2ui_flutter: ^0.8.0
  health_expert_renderer:
    path: ../../renderers/flutter
  http: ^1.2.0
  shared_preferences: ^2.3.0
  flutter_markdown_plus: ^2.0.2
dev_dependencies:
  flutter_test: {sdk: flutter}
  flutter_lints: ^6.0.0
```

- [ ] **Step 4: 装依赖、跑测试、analyze**

Run: `cd apps/flutter && flutter pub get && flutter test && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add apps/flutter
git commit -m "feat: scaffold the Flutter app for HealthExpert"
```

---

### Task 8: lib/api.dart — 传输契约与 SSE

**Files:**
- Create: `apps/flutter/lib/api.dart`
- Test: `apps/flutter/test/api_test.dart`

**Interfaces:**
- Consumes: 无（仅 `http`）。
- Produces（Task 10 消费）：
  - `const String serverOrigin = String.fromEnvironment('HEALTH_SERVER', defaultValue: 'http://127.0.0.1:8080');`
  - `class Meta { final String name; final String catalogId; final String defaultModel; final bool keyProvided; final List<String> openers; }` + `factory Meta.fromJson(Map<String, Object?> json)`
  - `class ChatRequest { final String sessionId; final String apiKey; final String? message; final String? model; final Object? a2ui; final Map<String, Object?>? metadata; final List<String>? surfaces; final Map<String, Object?>? client; final Map<String, Object?>? resume; Map<String, Object?> toJson(); }`
  - `sealed class ChatEvent` + 子类按 `docs/transport.md` 事件表：`SessionEvent(sessionId)`、`TextEvent(delta, round)`、`UiEvent(surfaceId?, messages, done?)`、`RetryEvent(reason)`、`UiErrorEvent(message, express?, source?)`、`ToolEvent(name, input, status)`、`ToolResultEvent(name, result, isError?)`、`UsageEvent(inputTokens, outputTokens, cacheReadTokens, cacheWriteTokens, thoughtTokens)`、`HealthEvent(health)`、`ResumeEvent(health)`、`ErrorEvent(message, retryable?)`、`DoneEvent(stopReason?)`、`TimingEvent(ms)`、`WarningEvent(message)`，各带 `static ChatEvent? fromJson(Map<String, Object?> json)`（`type` 不认识 → null）。
  - `Future<Meta> loadMeta({http.Client? client})`
  - `Stream<ChatEvent> chat(ChatRequest request, {http.Client? client})` — 永不 throw：非 200 → 单个 `ErrorEvent`（含状态码）；坏帧丢弃。
- 语义对齐 `apps/web/src/api.ts`（任务里不必读它，契约以 transport.md 为准）。

- [ ] **Step 1: 写失败测试**

`test/api_test.dart` 用 `package:http/testing.dart` 的 `MockClient`：
```dart
test('chat parses a multi-event SSE body in order', () async {
  final client = MockClient((request) async => http.Response(
    'data: {"type":"session","sessionId":"s-1"}\n\n'
    'data: {"type":"text","delta":"你好","round":0}\n\n'
    'data: {"type":"done"}\n\n', 200,
    headers: {'content-type': 'text/event-stream'}));
  final events = await chat(req(), client: client).toList();
  expect(events.map((e) => e.runtimeType).toList(),
      [SessionEvent, TextEvent, DoneEvent]);
});
test('chat buffers frames split across chunks', () async {
  final body = 'data: {"type":"text","delta":"分","round":0}\n\n'
               'data: {"type":"text","delta":"块","round":0}\n\n';
  final client = MockClient((request) async {
    final chunks = <List<int>>[utf8.encode(body.substring(0, 10)),
                               utf8.encode(body.substring(10))];
    return http.StreamedResponse(Stream.fromIterable(chunks), 200);
  });
  final events = await chat(req(), client: client).toList();
  expect(events.whereType<TextEvent>().map((e) => e.delta).join(), '分块');
});
test('chat drops malformed frames and keeps the rest', () async {...});
test('chat turns a refused request into an ErrorEvent', () async {
  final client = MockClient((request) async => http.Response('no', 500));
  final events = await chat(req(), client: client).toList();
  expect(events.single, isA<ErrorEvent>());
});
test('loadMeta throws on failure', () async {...});
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd apps/flutter && flutter test test/api_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `lib/api.dart`**

按 Interfaces 实现；SSE 解析：`utf8.decoder`（`allowMalformed: true`）累积到 `StringBuffer`，按 `'\n\n'` 切帧，行以 `data: ` 开头才 `jsonDecode`，`ChatEvent.fromJson` 返回 null 的丢弃。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd apps/flutter && flutter test test/api_test.dart && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add apps/flutter/lib/api.dart apps/flutter/test/api_test.dart
git commit -m "feat: the server transport contract as a Dart SSE client"
```

---

### Task 9: lib/surfaces.dart — 渲染器镜子

**Files:**
- Create: `apps/flutter/lib/surfaces.dart`
- Test: `apps/flutter/test/surfaces_test.dart`

**Interfaces:**
- Consumes: Task 6 的 `loadHealthCatalogBundle`；SDK `MessageProcessor`。
- Produces（Task 10 消费）：
  - `class Surfaces extends ChangeNotifier`
    - `void apply(List<Object?> messages)` — 逐条 `processMessagesWithErrors([message])`，错误进 `rejected`（≤50，`debugPrint`）；
    - `Map<String, Object?> metadata()` — `{'a2uiRendererCapabilities': <getRendererCapabilities(CapabilitiesOptions(versions: [A2uiProtocolVersion.v1_0])) 的 SDK JSON 序列化>}`，`getRendererDataModel(version: A2uiProtocolVersion.v1_0)` 非 null 时再加 `'a2uiRendererDataModel'`；
    - `List<String> ids()`；`SurfaceModel<ComponentImplementation>? get(String id)`；`bool has(String id)`（表面存在且根组件在）；
    - `List<RendererToAgentMessage> takeOutbound()` — 排空按压队列（`unifiedOutbound: true` 下 `outboundListener` 收到的 `ActionMessage` 入队；`ErrorMessage` 进 `rejected`）；
    - `void Function()? onOutbound` — 每次 `ActionMessage` 入队后调用（镜像 web 的 `surfaces.onPress`）；Task 10 在此触发按压回合；
    - `void clear()`。
  - 渲染器错误**不回发服务器**（web 的 `takeErrors` 同样无人调用，只记录）。

- [ ] **Step 1: 写失败测试**

`test/surfaces_test.dart`（widget 测试，`TestWidgetsFlutterBinding`）：
```dart
testWidgets('apply an example surface, then press its button', (tester) async {
  final surfaces = await Surfaces.forTest(); // loadHealthCatalogBundle → createHealthCatalog
  surfaces.apply(exampleMessages('10-log-steps.json'));
  expect(surfaces.ids(), ['inline-1']);
  expect(surfaces.metadata(), contains('a2uiRendererCapabilities'));
  await tester.pumpWidget(wrap(surfaces, 'inline-1'));
  await tester.tap(find.text('记 5000 步'));
  await tester.pumpAndSettle();
  final outbound = surfaces.takeOutbound();
  expect(outbound, hasLength(1));
  final action = (outbound.single as ActionMessage).action;
  expect(action.name, 'quickLog');
});
test('a rejected message lands in rejected and costs nothing else', () async {
  final surfaces = await Surfaces.forTest();
  surfaces.apply([{ 'version': '1.0', 'updateComponents': { 'surfaceId': 'x', 'components': [{ 'id': 'a', 'component': 'Nope' }]}}]);
  expect(surfaces.rejected, isNotEmpty);
});
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd apps/flutter && flutter test test/surfaces_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `lib/surfaces.dart`**

构造器用 `loadHealthCatalogBundle()` 结果建 catalog，`MessageProcessor<ComponentImplementation>(catalogs: [catalog], defaultVersion: A2uiProtocolVersion.v1_0, unifiedOutbound: true, outboundListener: ...)`；订阅 `model.onSurfaceCreated/onSurfaceDeleted` → `notifyListeners()`。`forTest` 是带 `TestWidgetsFlutterBinding.ensureInitialized()` 的工厂（测试与运行共用同一实现）。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd apps/flutter && flutter test test/surfaces_test.dart && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add apps/flutter/lib/surfaces.dart apps/flutter/test/surfaces_test.dart
git commit -m "feat: the renderer mirror that speaks A2UI v1.0 back to the agent"
```

---

### Task 10: lib/agent.dart — 回合状态机

**Files:**
- Create: `apps/flutter/lib/agent.dart`
- Test: `apps/flutter/test/agent_test.dart`

**Interfaces:**
- Consumes: Task 8 的 `chat`/`ChatRequest`/`ChatEvent`；Task 9 的 `Surfaces`。
- Produces（Task 11 消费）：
  - `class Agent extends ChangeNotifier`
    - `Agent({required Surfaces surfaces, required String apiKey, String? model, Future<Stream<ChatEvent>> Function(ChatRequest)? run})` — `run` 默认 `chat`（注入假流用）；
    - 字段：`sessionId`（初始 `'s-' + 12 位随机 hex`）、`List<ChatEntry> entries`、`Map<String, Object?> health`、`bool streaming`、`int turns`、`int inputTokens/outputTokens/cacheReadTokens`（`UsageEvent` 累加）；
    - `class ChatEntry { final ChatEntryKind kind; String text; String? surfaceId; bool answered; final List<ToolRecord> tools; }`（kind: user/model/tool/system；ToolRecord{name, input, result?, isError?}）；
    - `Future<void> send({String? message})` — `streaming` 时直接返回（busy 守卫）；构造 `ChatRequest{ sessionId, apiKey, message?, model?, a2ui: 有按压时 `RendererToAgentMessagePayload(surfaces.takeOutbound()).toJson()`, metadata: surfaces.metadata(), surfaces: surfaces.ids(), client: {'today': yyyy-MM-dd}, resume: {'health': health} }`，逐事件应用（同 `useAgent.ts` 的事件表：usage 累加、tool/tool_result 进 entry.tools、`done` 把当前助手 entry 的 `answered` 置 true），结束时 `streaming=false` 并 `notifyListeners`；
    - 按压接线：构造器里 `surfaces.onOutbound = () { if (!streaming) send(); }`（Task 9 的回调钩子）；
    - `void reset()`。
- 行为镜像 `apps/web/src/useAgent.ts`（事件应用顺序、`ui` 事件把 `surfaceId` 挂到当前助手 entry、`health`/`resume` 更新 `health` 字段、`error` 写进 entry 文本）。

- [ ] **Step 1: 写失败测试**

`test/agent_test.dart`（`Surfaces.forTest` + 注入的假 `run`）：
```dart
test('events flow into entries, health and session', () async {
  final requests = <ChatRequest>[];
  final agent = Agent(surfaces: await Surfaces.forTest(), apiKey: 'scripted',
    run: (req) { requests.add(req); return Stream.value(Stream.fromIterable([
      const SessionEvent('s-9'), const TextEvent('你好', 0),
      HealthEvent({'steps': 8432}), const DoneEvent()])); });
  await agent.send(message: 'hi');
  expect(agent.sessionId, 's-9');
  expect(agent.health['steps'], 8432);
  expect(agent.entries.where((e) => e.kind == ChatEntryKind.model).single.text, contains('你好'));
});
test('each turn carries capabilities, surfaces, today and resume.health', () async {
  // 第一回合收到 HealthEvent({'steps': 8432}) 后：
  expect(requests.last.metadata, contains('a2uiRendererCapabilities'));
  expect(requests.last.client!['today'], RegExp(r'^\d{4}-\d{2}-\d{2}$'));
  expect((requests.last.resume!['health'] as Map)['steps'], 8432);
});
test('sending while streaming is ignored', () async {
  final run = Completer<Stream<ChatEvent>>();
  // run 挂起期间再 send 两次 → requests.length == 1
});
test('usage events accumulate', () async {
  // 两个 UsageEvent(inputTokens: 10/5, outputTokens: 2/3) → agent.inputTokens == 15, outputTokens == 5
});
test('a press becomes a turn carrying its a2ui message', () async {
  // 用 10-log-steps 表面，tap 按钮 → run 收到 a2ui 非空、且是 RendererToAgentMessagePayload 序列化数组
});
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd apps/flutter && flutter test test/agent_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `lib/agent.dart`**

按 Interfaces 与 `useAgent.ts` 语义实现；按压→回合的接线放在 `Agent`（监听 Surfaces 的 outbound 通知，非流式时把 `takeOutbound()` 作为本轮 `a2ui` 发送）。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd apps/flutter && flutter test test/agent_test.dart && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add apps/flutter/lib/agent.dart apps/flutter/test/agent_test.dart
git commit -m "feat: the agent turn state machine over SSE"
```

---

### Task 11: UI — KeyGate、ChatPage、SurfaceView、入口

**Files:**
- Create: `apps/flutter/lib/ui/health_surface.dart`、`apps/flutter/lib/ui/key_gate_page.dart`、`apps/flutter/lib/ui/chat_page.dart`
- Modify: `apps/flutter/lib/main.dart`
- Test: `apps/flutter/test/key_gate_test.dart`、`apps/flutter/test/chat_page_test.dart`（替换 `smoke_test.dart`）

**Interfaces:**
- Consumes: Task 3 的 `HealthTheme`；Task 9 的 `Surfaces`；Task 10 的 `Agent`/`ChatEntry`；`flutter_markdown_plus` 的 Markdown builder。
- Produces:
  - `class HealthSurface extends StatelessWidget { final Surfaces surfaces; final String surfaceId; final bool interactive; }` — `surfaces.has(id)` 假 → `SizedBox.shrink()`；真 → `A2uiMarkdown(builder: <flutter_markdown_plus 的 builder>, child: IgnorePointer(ignoring: !interactive, child: A2uiSurface(surface: surfaces.get(id)!)))`；
  - `class KeyGatePage extends StatelessWidget { final Meta meta; final void Function(String key) onKey; }` — Key 输入框 + 「使用 Key」按钮 + 「脚本模式」按钮（`onKey('scripted')`）；
  - `class ChatPage extends StatelessWidget { final Agent agent; final Surfaces surfaces; final VoidCallback onReset; }` — 顶部 `HealthSurface(surfaceId: 'home', interactive: true)`；对话列表（user 气泡 / model 文本 `MarkdownBody` + inline `HealthSurface`，保持可交互——web 的 `SurfaceView` 默认 `interactive=true`，结束的回合仍可按压）；底部输入行（`streaming` 时禁用）与 `LinearProgressIndicator`；
  - `main.dart`：加载 `loadMeta()`；key 存 `shared_preferences`（键 `'health-expert:key'`）；`!meta.keyProvided && key 为空` → `KeyGatePage`，否则 `ChatPage`；`MaterialApp(theme: HealthTheme.light, darkTheme: HealthTheme.dark)`。

- [ ] **Step 1: 写失败测试**

`test/key_gate_test.dart`：
```dart
testWidgets('the scripted mode button reports key "scripted"', (tester) async {
  String? reported;
  await tester.pumpWidget(MaterialApp(home: KeyGatePage(meta: testMeta, onKey: (k) => reported = k)));
  await tester.tap(find.text('脚本模式'));
  expect(reported, 'scripted');
});
```
`test/chat_page_test.dart`（假 `run` 流先发 home 表面（40-home-overview 的 createSurface + 数据）再发文本事件）：
```dart
testWidgets('chat renders the home surface and streamed text', (tester) async {
  await tester.pumpWidget(buildApp());
  await tester.pumpAndSettle();
  expect(find.text('今日概览'), findsOneWidget);
  expect(find.text('你好'), findsOneWidget);
});
testWidgets('input is disabled while streaming', ...);
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd apps/flutter && flutter test test/key_gate_test.dart test/chat_page_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现三个页面与入口**

按 Interfaces 实现；`main.dart` 的 `HealthExpertRoot`（Task 7 的临时类）接上真流程。

- [ ] **Step 4: 跑测试确认通过**

Run: `cd apps/flutter && flutter test && flutter analyze`
Expected: PASS、No issues found。

- [ ] **Step 5: 提交**

```bash
git add apps/flutter/lib/ui apps/flutter/lib/main.dart apps/flutter/test
git commit -m "feat: the key gate, chat and surface views"
```

---

### Task 12: flutter.sh、check 全链、文档与终验

**Files:**
- Create: `scripts/flutter.sh`
- Modify: `package.json`、`AGENTS.md`、`docs/architecture.md`
- Test: 无新测试（终验即验证）

**Interfaces:**
- Consumes: Task 1 的 `check:flutter-catalog`；Task 2–11 全部产物。
- Produces: `scripts/flutter.sh`（Flutter 未安装 → 警告并 exit 0）；npm `check:flutter`；`check` 完整链。

- [ ] **Step 1: 写 flutter.sh 并接入 check**

`scripts/flutter.sh`：`command -v flutter` 不存在 → 打印 `flutter not found; skipping Flutter checks`、exit 0；否则 `cd renderers/flutter && flutter pub get && flutter analyze && flutter test` 后 `cd ../apps/flutter && flutter pub get && flutter analyze && flutter test`（`set -euo pipefail`，路径相对脚本位置）。
`package.json`：`"check:flutter": "sh scripts/flutter.sh"`；`"check": "npm run check:skills && npm run check:flutter-catalog && npm run check:flutter"`。

- [ ] **Step 2: 更新 AGENTS.md**

「运行、测试」表加两行：`Flutter analyze + 测试 | scripts/flutter.sh`；`生成文件是否最新 | npm run check`（该行说明扩为 skills + Flutter catalog 副本 + Flutter 测试）。「动手前要知道」加一节「Flutter 客户端」：官方 Dart SDK（`a2ui_core`/`a2ui_flutter`，协议 v1.0）；`renderers/flutter/`（健康组件 + equals + 主题，`assets/catalog.json` 是同步生成的副本、不手改）与 `apps/flutter/`（Windows 桌面优先，`HEALTH_SERVER` dart-define 可换服务器地址）；脚本模式同样可用（Key 表单点「脚本模式」）。

- [ ] **Step 3: 更新 docs/architecture.md**

三角色图加 Flutter 客户端（与 React 并列渲染同一批消息）；「与 travel-a2ui 的差异」删掉「没有 Flutter 客户端」条，改为「Flutter 客户端（`apps/flutter`）与原版 React 并列，共用 `a2ui_core`/`a2ui_flutter` SDK」。

- [ ] **Step 4: 全仓终验**

Run: `npm run check && npm test && npm run typecheck && cd apps/server && python -m pytest -q`
Expected: 全部通过（skills 最新、catalog 副本最新、Flutter analyze/test 全绿、web 与服务器测试全绿）。

- [ ] **Step 5: 手动冒烟并提交**

先 `python scripts/quickstart.sh` 起服务器（或已有），再：
Run: `cd apps/flutter && flutter run -d windows`
Expected: Key 门出现 → 点「脚本模式」→ 发「我今天走了 8432 步」→ home 面板与对话出卡片、数值随记录更新。手动验证后：

```bash
git add scripts/flutter.sh package.json AGENTS.md docs/architecture.md
git commit -m "feat: wire Flutter checks into the repo and document the client"
```
