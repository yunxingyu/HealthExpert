import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/agent.dart';
import 'package:health_expert_app/api.dart';
import 'package:health_expert_app/surfaces.dart';
import 'package:health_expert_app/ui/chat_page.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';

List<Object?> exampleMessages(String example) {
  final String file = File(
    '../../catalogs/a2ui-health/examples/$example',
  ).readAsStringSync();
  final Map<String, Object?> doc = jsonDecode(file) as Map<String, Object?>;
  final List<Object?> messages = doc['messages'] as List<Object?>;
  // The home overview binds /health; give it a record to show.
  return [
    ...messages,
    {
      'version': '1.0',
      'updateDataModel': {
        'surfaceId': 'home',
        'path': '/health',
        'value': {
          'steps': 8432,
          'sleepHours': 7.5,
          'heartRate': 62,
          'waterCups': 5,
          'goals': {'steps': 8000, 'waterCups': 8},
        },
      },
    },
  ];
}

const List<MembershipLevel> testLevels = [
  MembershipLevel(
    code: 'free',
    label: '普通会员',
    rank: 0,
    description: '基础健康记录与对话',
  ),
  MembershipLevel(
    code: 'plus',
    label: '高级会员',
    rank: 1,
    description: '进阶健康分析与个性化建议',
  ),
  MembershipLevel(
    code: 'premium',
    label: '尊享会员',
    rank: 2,
    description: '保健中心全部高级功能',
  ),
];

const User testUser = User(
  id: 'u1',
  username: 'alice',
  role: 'user',
  membershipLevel: 'free',
  isActive: true,
);

Widget buildApp(
  Agent agent,
  Surfaces surfaces, {
  VoidCallback? onChangeKey,
  Future<void> Function(String code)? onChangeMembership,
  VoidCallback? onLogout,
}) => MaterialApp(
  theme: HealthTheme.light,
  home: ChatPage(
    agent: agent,
    surfaces: surfaces,
    onReset: () {},
    onChangeKey: onChangeKey ?? () {},
    user: testUser,
    membershipLevels: testLevels,
    onChangeMembership: onChangeMembership ?? (_) async {},
    onLogout: onLogout ?? () {},
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('chat renders the home surface and streamed text', (
    tester,
  ) async {
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) => Future.value(
        Stream.fromIterable([
          UiEvent(
            surfaceId: 'home',
            messages: exampleMessages('40-home-overview.json'),
          ),
          const TextEvent('你好', 0),
          const DoneEvent(),
        ]),
      ),
    );
    await tester.pumpWidget(buildApp(agent, surfaces));
    await tester.enterText(find.byType(TextField), 'hi');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('今日概览'), findsOneWidget);
    expect(find.text('你好'), findsOneWidget);
    // 步数 appears on both the MetricCard and the GoalProgress.
    expect(find.text('8432'), findsWidgets);
  });

  testWidgets('input is disabled while streaming', (tester) async {
    final Surfaces surfaces = await Surfaces.load();
    final completer = Completer<Stream<ChatEvent>>();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) => completer.future,
    );
    await tester.pumpWidget(buildApp(agent, surfaces));
    unawaited(agent.send(message: 'hi'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    completer.complete(const Stream<ChatEvent>.empty());
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
  });

  testWidgets('a turn with an inline surface then home shows the inline card', (
    tester,
  ) async {
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) => Future.value(
        Stream.fromIterable([
          UiEvent(
            surfaceId: 'inline-1',
            messages: exampleMessages('10-log-steps.json'),
          ),
          UiEvent(
            surfaceId: 'home',
            messages: exampleMessages('40-home-overview.json'),
          ),
          const TextEvent('记下了', 0),
          const DoneEvent(),
        ]),
      ),
    );
    await tester.pumpWidget(buildApp(agent, surfaces));
    await tester.enterText(find.byType(TextField), '我今天走了 8432 步');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('记 5000 步'), findsOneWidget);
    expect(find.text('今日概览'), findsOneWidget);
  });

  testWidgets('a finished inline card is pressable and sends its action', (
    tester,
  ) async {
    final requests = <ChatRequest>[];
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) {
        requests.add(req);
        if (requests.length == 1) {
          return Future.value(
            Stream.fromIterable([
              UiEvent(
                surfaceId: 'inline-1',
                messages: exampleMessages('10-log-steps.json'),
              ),
              const DoneEvent(),
            ]),
          );
        }
        return Future.value(const Stream<ChatEvent>.empty());
      },
    );
    await tester.pumpWidget(buildApp(agent, surfaces));
    await tester.enterText(find.byType(TextField), '我今天走了 8432 步');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记 5000 步'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    final a2ui = requests.last.a2ui! as List<Object?>;
    expect(((a2ui.first! as Map)['action'] as Map)['name'], 'quickLog');
  });

  testWidgets('the change-key action is offered and calls back', (
    tester,
  ) async {
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) => Future.value(const Stream<ChatEvent>.empty()),
    );
    var changed = false;
    await tester.pumpWidget(
      buildApp(agent, surfaces, onChangeKey: () => changed = true),
    );
    await tester.tap(find.byTooltip('换一个 API Key'));
    await tester.pumpAndSettle();
    expect(changed, isTrue);
  });

  testWidgets('the account menu shows the user and signs out', (tester) async {
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) => Future.value(const Stream<ChatEvent>.empty()),
    );
    var loggedOut = false;
    await tester.pumpWidget(
      buildApp(agent, surfaces, onLogout: () => loggedOut = true),
    );
    expect(find.text('alice'), findsOneWidget);
    expect(find.text('普通会员'), findsOneWidget);
    await tester.tap(find.byTooltip('账号'));
    await tester.pumpAndSettle();
    expect(find.text('高级会员'), findsOneWidget);
    expect(find.text('尊享会员'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.text('退出登录'));
    await tester.pumpAndSettle();
    expect(loggedOut, isTrue);
  });

  testWidgets('choosing a membership level reports its code', (
    tester,
  ) async {
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) => Future.value(const Stream<ChatEvent>.empty()),
    );
    String? changed;
    await tester.pumpWidget(
      buildApp(
        agent,
        surfaces,
        onChangeMembership: (code) async => changed = code,
      ),
    );
    await tester.tap(find.byTooltip('账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('高级会员'));
    await tester.pumpAndSettle();
    expect(changed, 'plus');
  });

  testWidgets('a failed membership change shows a snack bar', (tester) async {
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) => Future.value(const Stream<ChatEvent>.empty()),
    );
    await tester.pumpWidget(
      buildApp(
        agent,
        surfaces,
        onChangeMembership: (_) async =>
            throw const ApiException(403, '会员等级不可用'),
      ),
    );
    await tester.tap(find.byTooltip('账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('高级会员'));
    await tester.pumpAndSettle();
    expect(find.text('会员等级不可用'), findsOneWidget);
    // Let the snack bar time out so no timer is left pending.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
