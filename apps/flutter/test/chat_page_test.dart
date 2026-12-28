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

Widget buildApp(Agent agent, Surfaces surfaces) => MaterialApp(
  theme: HealthTheme.light,
  home: ChatPage(
    agent: agent,
    surfaces: surfaces,
    onReset: () {},
    onChangeKey: () {},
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
      run: (req) => Future.value(const Stream<ChatEvent>.empty()),
    );
    var changed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: HealthTheme.light,
        home: ChatPage(
          agent: agent,
          surfaces: surfaces,
          onReset: () {},
          onChangeKey: () => changed = true,
        ),
      ),
    );
    await tester.tap(find.byTooltip('换一个 API Key'));
    await tester.pumpAndSettle();
    expect(changed, isTrue);
  });
}
