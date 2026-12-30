import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ChatRequest req() => const ChatRequest(
  sessionId: 's-1',
  apiKey: 'scripted',
  token: 't',
  message: 'hi',
);

http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> userJson({
  String username = 'alice',
  String? displayName = 'Alice',
  String role = 'user',
  String membershipLevel = 'free',
  bool isActive = true,
}) => {
  'id': '11111111-1111-1111-1111-111111111111',
  'username': username,
  'display_name': displayName,
  'email': null,
  'role': role,
  'membership_level': membershipLevel,
  'is_active': isActive,
  'created_at': '2026-12-30T00:00:00Z',
  'last_login_at': '2026-12-30T01:00:00Z',
};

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

  test('chat sends the bearer token', () async {
    String? auth;
    final client = MockClient((request) async {
      auth = request.headers['authorization'];
      return http.Response('data: {"type":"done"}\n\n', 200);
    });
    await chat(req(), client: client).toList();
    expect(auth, 'Bearer t');
  });

  test('chat 401 yields AuthExpiredEvent', () async {
    final client = MockClient(
      (request) async =>
          http.Response('{"detail":"Could not validate credentials"}', 401),
    );
    final events = await chat(req(), client: client).toList();
    expect(events.single, isA<AuthExpiredEvent>());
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
          'membershipLevels': [
            {
              'code': 'free',
              'label': '普通会员',
              'rank': 0,
              'description': '基础健康记录与对话',
            },
            {
              'code': 'plus',
              'label': '高级会员',
              'rank': 1,
              'description': '进阶健康分析与个性化建议',
            },
            {
              'code': 'premium',
              'label': '尊享会员',
              'rank': 2,
              'description': '保健中心全部高级功能',
            },
          ],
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
    expect(meta.membershipLevels.map((level) => level.code).toList(), [
      'free',
      'plus',
      'premium',
    ]);
    expect(meta.membershipLevels[1].label, '高级会员');
    expect(meta.membershipLevels[2].rank, 2);
    expect(meta.membershipLevels[0].description, '基础健康记录与对话');
  });

  test('loadMeta throws on failure', () async {
    final client = MockClient((request) async => http.Response('no', 500));
    expect(() => loadMeta(client: client), throwsA(anything));
  });

  test('login posts credentials and parses the auth result', () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return jsonResponse({
        'access_token': 'tok-1',
        'token_type': 'bearer',
        'user': userJson(role: 'admin', membershipLevel: 'premium'),
      }, 200);
    });
    final result = await login('alice', 'secret', client: client);
    expect(seen.method, 'POST');
    expect(seen.url.path, '/api/auth/login');
    expect(jsonDecode(seen.body), {'username': 'alice', 'password': 'secret'});
    expect(result.token, 'tok-1');
    expect(result.user.username, 'alice');
    expect(result.user.displayName, 'Alice');
    expect(result.user.membershipLevel, 'premium');
    expect(result.user.isAdmin, isTrue);
    expect(result.user.isActive, isTrue);
    expect(result.user.lastLoginAt, '2026-12-30T01:00:00Z');
  });

  test('login throws ApiException with the server detail', () async {
    final client = MockClient(
      (request) async => jsonResponse({'detail': 'Invalid credentials'}, 401),
    );
    await expectLater(
      login('alice', 'wrong', client: client),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.message, 'message', 'Invalid credentials')
            .having((e) => e.toString(), 'toString', 'Invalid credentials'),
      ),
    );
  });

  test('register posts account details and parses the auth result', () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return jsonResponse({
        'access_token': 'tok-2',
        'token_type': 'bearer',
        'user': userJson(),
      }, 201);
    });
    final result = await register(
      'alice',
      'secret',
      displayName: 'Alice',
      client: client,
    );
    expect(seen.method, 'POST');
    expect(seen.url.path, '/api/auth/register');
    expect(jsonDecode(seen.body), {
      'username': 'alice',
      'password': 'secret',
      'display_name': 'Alice',
    });
    expect(result.token, 'tok-2');
    expect(result.user.membershipLevel, 'free');
    expect(result.user.isAdmin, isFalse);
  });

  test('register omits display_name when not given', () async {
    late Map<String, Object?> sent;
    final client = MockClient((request) async {
      sent = (jsonDecode(request.body) as Map).cast<String, Object?>();
      return jsonResponse({
        'access_token': 'tok-2',
        'user': userJson(username: 'bob', displayName: null),
      }, 201);
    });
    final result = await register('bob', 'pw', client: client);
    expect(sent, {'username': 'bob', 'password': 'pw'});
    expect(result.user.displayName, isNull);
  });

  test('fetchMe sends the bearer token and parses the user', () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return jsonResponse(userJson(membershipLevel: 'plus'), 200);
    });
    final user = await fetchMe('tok-3', client: client);
    expect(seen.method, 'GET');
    expect(seen.url.path, '/api/auth/me');
    expect(seen.headers['authorization'], 'Bearer tok-3');
    expect(user.id, '11111111-1111-1111-1111-111111111111');
    expect(user.membershipLevel, 'plus');
    expect(user.isAdmin, isFalse);
  });

  test('fetchMe throws ApiException with status and detail', () async {
    for (final (status, detail) in [
      (401, 'Could not validate credentials'),
      (403, 'Account disabled'),
    ]) {
      final client = MockClient(
        (request) async => jsonResponse({'detail': detail}, status),
      );
      await expectLater(
        fetchMe('t', client: client),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', status)
              .having((e) => e.message, 'message', detail)
              .having((e) => e.toString(), 'toString', detail),
        ),
      );
    }
  });

  test('ApiException falls back to the status text', () async {
    final client = MockClient(
      (request) async => http.Response(
        'not json',
        500,
        reasonPhrase: 'Internal Server Error',
      ),
    );
    await expectLater(
      fetchMe('t', client: client),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 500)
            .having((e) => e.message, 'message', 'Internal Server Error'),
      ),
    );
  });

  test('updateMyMembership patches the level with the bearer token', () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return jsonResponse(userJson(membershipLevel: 'premium'), 200);
    });
    final user = await updateMyMembership('tok-4', 'premium', client: client);
    expect(seen.method, 'PATCH');
    expect(seen.url.path, '/api/auth/me/membership');
    expect(seen.headers['authorization'], 'Bearer tok-4');
    expect(jsonDecode(seen.body), {'membership_level': 'premium'});
    expect(user.membershipLevel, 'premium');
  });

  test('updateMyMembership throws ApiException with the server detail', () async {
    final client = MockClient(
      (request) async => jsonResponse({'detail': '未知的会员等级: gold'}, 422),
    );
    await expectLater(
      updateMyMembership('tok-4', 'gold', client: client),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.message, 'message', '未知的会员等级: gold'),
      ),
    );
  });

  test('User.fromJson defaults missing optional fields', () {
    final user = User.fromJson({'id': 'u-1', 'username': 'bob'});
    expect(user.id, 'u-1');
    expect(user.username, 'bob');
    expect(user.displayName, isNull);
    expect(user.email, isNull);
    expect(user.role, 'user');
    expect(user.membershipLevel, 'free');
    expect(user.isActive, isTrue);
    expect(user.lastLoginAt, isNull);
    expect(user.isAdmin, isFalse);
  });
}
