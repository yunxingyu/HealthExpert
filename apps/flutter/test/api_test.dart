import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ChatRequest req() =>
    const ChatRequest(sessionId: 's-1', apiKey: 'scripted', message: 'hi');

void main() {
  test('chat parses a multi-event SSE body in order', () async {
    final client = MockClient(
      (request) async => http.Response(
        'data: {"type":"session","sessionId":"s-1"}\n\n'
        'data: {"type":"text","delta":"你好","round":0}\n\n'
        'data: {"type":"done"}\n\n',
        200,
        headers: {'content-type': 'text/event-stream; charset=utf-8'},
      ),
    );
    final events = await chat(req(), client: client).toList();
    expect(events.map((e) => e.runtimeType).toList(), [
      SessionEvent,
      TextEvent,
      DoneEvent,
    ]);
  });

  test('chat buffers frames split across chunks', () async {
    final body =
        'data: {"type":"text","delta":"分","round":0}\n\n'
        'data: {"type":"text","delta":"块","round":0}\n\n';
    final client = MockClient.streaming((request, bodyStream) async {
      final chunks = <List<int>>[
        utf8.encode(body.substring(0, 10)),
        utf8.encode(body.substring(10)),
      ];
      return http.StreamedResponse(Stream.fromIterable(chunks), 200);
    });
    final events = await chat(req(), client: client).toList();
    expect(events.whereType<TextEvent>().map((e) => e.delta).join(), '分块');
  });

  test('chat drops malformed frames and keeps the rest', () async {
    final client = MockClient(
      (request) async => http.Response(
        'data: not json\n\n'
        'data: {"type":"text","delta":"ok","round":0}\n\n'
        'data: {"type":"mystery"}\n\n'
        'data: {"type":"done"}\n\n',
        200,
      ),
    );
    final events = await chat(req(), client: client).toList();
    expect(events.map((e) => e.runtimeType).toList(), [
      TextEvent,
      DoneEvent,
    ]);
  });

  test('chat turns a refused request into an ErrorEvent', () async {
    final client = MockClient((request) async => http.Response('no', 500));
    final events = await chat(req(), client: client).toList();
    expect(events.single, isA<ErrorEvent>());
  });

  test('chat turns a mid-stream error into an ErrorEvent', () async {
    final client = MockClient.streaming((request, bodyStream) async {
      Stream<List<int>> body() async* {
        yield utf8.encode('data: {"type":"text","delta":"a","round":0}\n\n');
        throw const SocketException('connection reset');
      }

      return http.StreamedResponse(body(), 200);
    });
    final events = await chat(req(), client: client).toList();
    expect(events.first, isA<TextEvent>());
    expect(events.last, isA<ErrorEvent>());
  });

  test('loadMeta reads the meta document', () async {
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({
          'name': 'HealthExpert',
          'catalogId': 'catalog',
          'defaultModel': 'deepseek-chat',
          'keyProvided': true,
          'openers': ['我今天走了 8432 步'],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    final meta = await loadMeta(client: client);
    expect(meta.name, 'HealthExpert');
    expect(meta.catalogId, 'catalog');
    expect(meta.defaultModel, 'deepseek-chat');
    expect(meta.keyProvided, true);
    expect(meta.openers, ['我今天走了 8432 步']);
  });

  test('loadMeta throws on failure', () async {
    final client = MockClient((request) async => http.Response('no', 500));
    expect(() => loadMeta(client: client), throwsA(anything));
  });
}
