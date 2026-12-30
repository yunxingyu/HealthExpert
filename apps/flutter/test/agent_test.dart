import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/agent.dart';
import 'package:health_expert_app/api.dart';
import 'package:health_expert_app/surfaces.dart';
import 'package:material_ui/material_ui.dart';

List<Object?> exampleMessages(String example) {
  final String file = File(
    '../../catalogs/a2ui-health/examples/$example',
  ).readAsStringSync();
  final Map<String, Object?> doc = jsonDecode(file) as Map<String, Object?>;
  return doc['messages'] as List<Object?>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('events flow into entries, health and session', () async {
    final requests = <ChatRequest>[];
    final agent = Agent(
      surfaces: await Surfaces.load(),
      apiKey: 'scripted',
      token: 't',
      run: (req) {
        requests.add(req);
        return Future.value(
          Stream.fromIterable(const [
            SessionEvent('s-9'),
            TextEvent('你好', 0),
            HealthEvent({'steps': 8432}),
            DoneEvent(),
          ]),
        );
      },
    );
    await agent.send(message: 'hi');
    expect(agent.sessionId, 's-9');
    expect(agent.health['steps'], 8432);
    expect(
      agent.entries
          .where((e) => e.kind == ChatEntryKind.model)
          .single
          .text,
      contains('你好'),
    );
    expect(agent.turns, 1);
    expect(agent.streaming, false);
  });

  test(
    'each turn carries capabilities, surfaces, today and resume.health',
    () async {
      final requests = <ChatRequest>[];
      final agent = Agent(
        surfaces: await Surfaces.load(),
        apiKey: 'scripted',
        token: 't',
        run: (req) {
          requests.add(req);
          return Future.value(
            Stream.fromIterable(const [
              HealthEvent({'steps': 8432}),
              DoneEvent(),
            ]),
          );
        },
      );
      await agent.send(message: 'hi');
      await agent.send(message: 'again');
      final ChatRequest second = requests.last;
      expect(second.metadata, contains('a2uiRendererCapabilities'));
      expect(second.client!['today'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect((second.resume!['health'] as Map)['steps'], 8432);
      expect(second.surfaces, isEmpty);
      expect(second.message, 'again');
    },
  );

  test('sending while streaming is ignored', () async {
    final requests = <ChatRequest>[];
    final completer = Completer<Stream<ChatEvent>>();
    final agent = Agent(
      surfaces: await Surfaces.load(),
      apiKey: 'scripted',
      token: 't',
      run: (req) {
        requests.add(req);
        return completer.future;
      },
    );
    final Future<void> first = agent.send(message: 'one');
    await agent.send(message: 'two');
    await agent.send(message: 'three');
    expect(requests, hasLength(1));
    completer.complete(const Stream<ChatEvent>.empty());
    await first;
    expect(agent.streaming, false);
  });

  test('usage events accumulate', () async {
    final agent = Agent(
      surfaces: await Surfaces.load(),
      apiKey: 'scripted',
      token: 't',
      run: (req) => Future.value(
        Stream.fromIterable(const [
          UsageEvent(
            inputTokens: 10,
            outputTokens: 2,
            cacheReadTokens: 1,
            cacheWriteTokens: 0,
            thoughtTokens: 0,
          ),
          UsageEvent(
            inputTokens: 5,
            outputTokens: 3,
            cacheReadTokens: 4,
            cacheWriteTokens: 0,
            thoughtTokens: 0,
          ),
          DoneEvent(),
        ]),
      ),
    );
    await agent.send(message: 'hi');
    expect(agent.inputTokens, 15);
    expect(agent.outputTokens, 5);
    expect(agent.cacheReadTokens, 5);
  });

  testWidgets('a press becomes a turn carrying its a2ui message', (
    tester,
  ) async {
    final requests = <ChatRequest>[];
    final surfaces = await Surfaces.load();
    Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) {
        requests.add(req);
        return Future.value(const Stream<ChatEvent>.empty());
      },
    );
    surfaces.apply(exampleMessages('10-log-steps.json'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: A2uiSurface(surface: surfaces.get('inline-1')!)),
      ),
    );
    await tester.tap(find.text('记 5000 步'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    final Object? a2ui = requests.single.a2ui;
    expect(a2ui, isA<List<Object?>>());
    final first = (a2ui! as List<Object?>).first as Map;
    expect((first['action'] as Map)['name'], 'quickLog');
  });

  testWidgets('a press during streaming is discarded, not sent next turn', (
    tester,
  ) async {
    final requests = <ChatRequest>[];
    final completer = Completer<Stream<ChatEvent>>();
    final surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: 'scripted',
      token: 't',
      run: (req) {
        requests.add(req);
        if (requests.length == 1) return completer.future;
        return Future.value(const Stream<ChatEvent>.empty());
      },
    );
    surfaces.apply(exampleMessages('10-log-steps.json'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: A2uiSurface(surface: surfaces.get('inline-1')!)),
      ),
    );
    final Future<void> first = agent.send(message: 'first');
    await tester.pump();
    await tester.tap(find.text('记 5000 步'));
    await tester.pump();
    completer.complete(const Stream<ChatEvent>.empty());
    await first;
    await tester.pumpAndSettle();
    await agent.send(message: 'typed next message');
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    expect(requests.last.a2ui, isNull);
    expect(requests.last.message, 'typed next message');
  });

  test('sends the token on every request', () async {
    ChatRequest? captured;
    final agent = Agent(
      surfaces: await Surfaces.load(),
      apiKey: 'scripted',
      token: 't',
      run: (req) {
        captured = req;
        return Future.value(const Stream<ChatEvent>.empty());
      },
    );
    await agent.send(message: 'hi');
    expect(captured, isNotNull);
    expect(captured!.token, 't');
  });

  test(
    'auth expiry calls onAuthExpired and appends the re-login prompt',
    () async {
      int expired = 0;
      final agent = Agent(
        surfaces: await Surfaces.load(),
        apiKey: 'scripted',
        token: 't',
        onAuthExpired: () => expired += 1,
        run: (req) => Future.value(
          Stream.fromIterable(const [
            TextEvent('部分回复', 0),
            AuthExpiredEvent(),
          ]),
        ),
      );
      await agent.send(message: 'hi');
      expect(expired, 1);
      final ChatEntry reply = agent.entries
          .where((e) => e.kind == ChatEntryKind.model)
          .single;
      expect(reply.text, '部分回复\n登录已过期，请重新登录');
      expect(reply.answered, true);
    },
  );

  test('auth expiry with no text shows the re-login prompt alone', () async {
    int expired = 0;
    final agent = Agent(
      surfaces: await Surfaces.load(),
      apiKey: 'scripted',
      token: 't',
      onAuthExpired: () => expired += 1,
      run: (req) =>
          Future.value(Stream.fromIterable(const [AuthExpiredEvent()])),
    );
    await agent.send(message: 'hi');
    expect(expired, 1);
    final ChatEntry reply = agent.entries
        .where((e) => e.kind == ChatEntryKind.model)
        .single;
    expect(reply.text, '登录已过期，请重新登录');
    expect(reply.answered, true);
    expect(agent.streaming, false);
  });
}
