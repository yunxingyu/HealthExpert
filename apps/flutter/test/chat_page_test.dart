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
  home: ChatPage(agent: agent, surfaces: surfaces, onReset: () {}),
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
}
