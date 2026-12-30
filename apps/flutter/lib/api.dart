/// The HTTP API behind the app, and the types that describe it.
///
/// The contract is in `docs/transport.md`; this file is only the client side
/// of it, mirroring `apps/web/src/api.ts`. The API key is sent in the request
/// body, used once, and never stored on the server. Account requests carry the
/// session token as `Authorization: Bearer`.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

/// Where the server is. Change it with
/// `--dart-define=HEALTH_SERVER=http://host:port`.
const String serverOrigin = String.fromEnvironment(
  'HEALTH_SERVER',
  defaultValue: 'http://127.0.0.1:8080',
);

String _str(Object? value) => value is String ? value : '';
String? _optStr(Object? value) => value is String ? value : null;
int _int(Object? value) => value is num ? value.toInt() : 0;
bool? _optBool(Object? value) => value is bool ? value : null;
Map<String, Object?> _map(Object? value) =>
    value is Map ? value.cast<String, Object?>() : const <String, Object?>{};
List<Object?> _list(Object? value) =>
    value is List ? value : const <Object?>[];

/// One membership tier, as `/api/meta` describes it.
class MembershipLevel {
  const MembershipLevel({
    required this.code,
    required this.label,
    required this.rank,
    required this.description,
  });

  factory MembershipLevel.fromJson(Map<String, Object?> json) =>
      MembershipLevel(
        code: _str(json['code']),
        label: _str(json['label']),
        rank: _int(json['rank']),
        description: _str(json['description']),
      );

  final String code;
  final String label;
  final int rank;
  final String description;
}

/// What `/api/meta` says the client needs to configure itself.
class Meta {
  const Meta({
    required this.name,
    required this.catalogId,
    required this.defaultModel,
    required this.keyProvided,
    required this.openers,
    this.membershipLevels = const [],
  });

  factory Meta.fromJson(Map<String, Object?> json) => Meta(
    name: _str(json['name']),
    catalogId: _str(json['catalogId']),
    defaultModel: _str(json['defaultModel']),
    keyProvided: json['keyProvided'] == true,
    openers: [
      for (final Object? opener in _list(json['openers']))
        if (opener is String) opener,
    ],
    membershipLevels: [
      for (final Object? level in _list(json['membershipLevels']))
        if (level is Map) MembershipLevel.fromJson(level.cast<String, Object?>()),
    ],
  );

  final String name;
  final String catalogId;
  final String defaultModel;
  final bool keyProvided;
  final List<String> openers;
  final List<MembershipLevel> membershipLevels;
}

/// A signed-in account, as `/api/auth/*` returns it.
class User {
  const User({
    required this.id,
    required this.username,
    this.displayName,
    this.email,
    this.role = 'user',
    this.membershipLevel = 'free',
    this.isActive = true,
    this.lastLoginAt,
  });

  factory User.fromJson(Map<String, Object?> json) {
    final String role = _str(json['role']);
    final String level = _str(json['membership_level']);
    return User(
      id: _str(json['id']),
      username: _str(json['username']),
      displayName: _optStr(json['display_name']),
      email: _optStr(json['email']),
      role: role.isEmpty ? 'user' : role,
      membershipLevel: level.isEmpty ? 'free' : level,
      isActive: json['is_active'] is bool ? json['is_active'] as bool : true,
      lastLoginAt: _optStr(json['last_login_at']),
    );
  }

  final String id;
  final String username;
  final String? displayName;
  final String? email;
  final String role;
  final String membershipLevel;
  final bool isActive;
  final String? lastLoginAt;

  bool get isAdmin => role == 'admin';
}

/// A successful login or registration: the bearer token and its account.
class AuthResult {
  const AuthResult({required this.token, required this.user});

  final String token;
  final User user;
}

/// A non-2xx response from an account endpoint.
class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Everything a turn's request carries.
class ChatRequest {
  const ChatRequest({
    required this.sessionId,
    required this.apiKey,
    required this.token,
    this.message,
    this.model,
    this.a2ui,
    this.metadata,
    this.surfaces,
    this.client,
    this.resume,
  });

  final String sessionId;
  final String apiKey;
  final String token;
  final String? message;
  final String? model;
  final Object? a2ui;
  final Map<String, Object?>? metadata;
  final List<String>? surfaces;
  final Map<String, Object?>? client;
  final Map<String, Object?>? resume;

  Map<String, Object?> toJson() => {
    'sessionId': sessionId,
    'apiKey': apiKey,
    if (message != null) 'message': message,
    if (model != null) 'model': model,
    if (a2ui != null) 'a2ui': a2ui,
    if (metadata != null) 'metadata': metadata,
    if (surfaces != null) 'surfaces': surfaces,
    if (client != null) 'client': client,
    if (resume != null) 'resume': resume,
  };
}

/// One event of a turn, as the server's SSE stream reports it.
sealed class ChatEvent {
  const ChatEvent();

  /// The event [json] names, or null when the type is not one this client
  /// knows.
  static ChatEvent? fromJson(Map<String, Object?> json) {
    return switch (json['type']) {
      'session' => SessionEvent(_str(json['sessionId'])),
      'warning' => WarningEvent(_str(json['message'])),
      'text' => TextEvent(_str(json['delta']), _int(json['round'])),
      'ui' => UiEvent(
        surfaceId: _optStr(json['surfaceId']),
        messages: _list(json['messages']),
        done: _optBool(json['done']),
      ),
      'retry' => RetryEvent(_str(json['reason'])),
      'ui_error' => UiErrorEvent(
        _str(json['message']),
        express: _optStr(json['express']),
        source: _optStr(json['source']),
      ),
      'tool' => ToolEvent(
        _str(json['name']),
        json['input'],
        _str(json['status']),
      ),
      'tool_result' => ToolResultEvent(
        _str(json['name']),
        json['result'],
        isError: _optBool(json['isError']),
      ),
      'usage' => UsageEvent(
        inputTokens: _int(json['inputTokens']),
        outputTokens: _int(json['outputTokens']),
        cacheReadTokens: _int(json['cacheReadTokens']),
        cacheWriteTokens: _int(json['cacheWriteTokens']),
        thoughtTokens: _int(json['thoughtTokens']),
      ),
      'health' => HealthEvent(_map(json['health'])),
      'resume' => ResumeEvent(_map(json['health'])),
      'error' => ErrorEvent(
        _str(json['message']),
        retryable: _optBool(json['retryable']),
      ),
      'done' => DoneEvent(stopReason: _optStr(json['stopReason'])),
      'timing' => TimingEvent(_map(json['ms'])),
      _ => null,
    };
  }
}

class SessionEvent extends ChatEvent {
  const SessionEvent(this.sessionId);
  final String sessionId;
}

class WarningEvent extends ChatEvent {
  const WarningEvent(this.message);
  final String message;
}

class TextEvent extends ChatEvent {
  const TextEvent(this.delta, this.round);
  final String delta;
  final int round;
}

class UiEvent extends ChatEvent {
  const UiEvent({this.surfaceId, required this.messages, this.done});
  final String? surfaceId;
  final List<Object?> messages;
  final bool? done;
}

class RetryEvent extends ChatEvent {
  const RetryEvent(this.reason);
  final String reason;
}

class UiErrorEvent extends ChatEvent {
  const UiErrorEvent(this.message, {this.express, this.source});
  final String message;
  final String? express;
  final String? source;
}

class ToolEvent extends ChatEvent {
  const ToolEvent(this.name, this.input, this.status);
  final String name;
  final Object? input;
  final String status;
}

class ToolResultEvent extends ChatEvent {
  const ToolResultEvent(this.name, this.result, {this.isError});
  final String name;
  final Object? result;
  final bool? isError;
}

class UsageEvent extends ChatEvent {
  const UsageEvent({
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheWriteTokens,
    required this.thoughtTokens,
  });
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
  final int thoughtTokens;
}

class HealthEvent extends ChatEvent {
  const HealthEvent(this.health);
  final Map<String, Object?> health;
}

class ResumeEvent extends ChatEvent {
  const ResumeEvent(this.health);
  final Map<String, Object?> health;
}

class ErrorEvent extends ChatEvent {
  const ErrorEvent(this.message, {this.retryable});
  final String message;
  final bool? retryable;
}

/// The bearer token was rejected; the app should sign the user out.
class AuthExpiredEvent extends ChatEvent {
  const AuthExpiredEvent();
}

class DoneEvent extends ChatEvent {
  const DoneEvent({this.stopReason});
  final String? stopReason;
}

class TimingEvent extends ChatEvent {
  const TimingEvent(this.ms);
  final Map<String, Object?> ms;
}

/// Reads the server's self-configuration.
Future<Meta> loadMeta({http.Client? client}) async {
  final http.Client c = client ?? http.Client();
  try {
    final http.Response response = await c.get(
      Uri.parse('$serverOrigin/api/meta'),
    );
    if (response.statusCode != 200) {
      throw http.ClientException(
        'meta failed (${response.statusCode})',
        response.request?.url,
      );
    }
    final Object? json = jsonDecode(utf8.decode(response.bodyBytes));
    return Meta.fromJson((json as Map).cast<String, Object?>());
  } finally {
    if (client == null) c.close();
  }
}

Object? _decodeBody(http.Response response) =>
    jsonDecode(utf8.decode(response.bodyBytes));

ApiException _apiError(http.Response response) {
  final String? reason = response.reasonPhrase;
  String message = reason != null && reason.isNotEmpty
      ? reason
      : 'request failed (${response.statusCode})';
  try {
    final Object? parsed = _decodeBody(response);
    if (parsed is Map && parsed['detail'] is String) {
      final String detail = parsed['detail'] as String;
      if (detail.isNotEmpty) message = detail;
    }
  } catch (_) {
    // The status text is all there is.
  }
  return ApiException(response.statusCode, message);
}

AuthResult _authResult(http.Response response) {
  final Map<String, Object?> body = _map(_decodeBody(response));
  return AuthResult(
    token: _str(body['access_token']),
    user: User.fromJson(_map(body['user'])),
  );
}

/// Signs in and returns the bearer token with its account.
Future<AuthResult> login(
  String username,
  String password, {
  http.Client? client,
}) async {
  final http.Client c = client ?? http.Client();
  try {
    final http.Response response = await c.post(
      Uri.parse('$serverOrigin/api/auth/login'),
      headers: const {'content-type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _apiError(response);
    }
    return _authResult(response);
  } finally {
    if (client == null) c.close();
  }
}

/// Creates an account and signs it in.
Future<AuthResult> register(
  String username,
  String password, {
  String? displayName,
  http.Client? client,
}) async {
  final http.Client c = client ?? http.Client();
  try {
    final http.Response response = await c.post(
      Uri.parse('$serverOrigin/api/auth/register'),
      headers: const {'content-type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'password': password,
        if (displayName != null) 'display_name': displayName,
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _apiError(response);
    }
    return _authResult(response);
  } finally {
    if (client == null) c.close();
  }
}

/// The account the bearer [token] belongs to.
Future<User> fetchMe(String token, {http.Client? client}) async {
  final http.Client c = client ?? http.Client();
  try {
    final http.Response response = await c.get(
      Uri.parse('$serverOrigin/api/auth/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    if (response.statusCode != 200) {
      throw _apiError(response);
    }
    return User.fromJson(_map(_decodeBody(response)));
  } finally {
    if (client == null) c.close();
  }
}

/// Moves the signed-in account to membership level [level].
Future<User> updateMyMembership(
  String token,
  String level, {
  http.Client? client,
}) async {
  final http.Client c = client ?? http.Client();
  try {
    final http.Response response = await c.patch(
      Uri.parse('$serverOrigin/api/auth/me/membership'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $token',
      },
      body: jsonEncode({'membership_level': level}),
    );
    if (response.statusCode != 200) {
      throw _apiError(response);
    }
    return User.fromJson(_map(_decodeBody(response)));
  } finally {
    if (client == null) c.close();
  }
}

/// One turn, as server-sent events.
///
/// Never throws: a refused request or a broken stream is reported as an
/// [ErrorEvent], and a rejected bearer token as an [AuthExpiredEvent], so the
/// transcript always says what happened. A frame that is not JSON, or names an
/// event type this client does not know, is dropped.
Stream<ChatEvent> chat(ChatRequest request, {http.Client? client}) async* {
  final http.Client c = client ?? http.Client();
  try {
    final http.Request req =
        http.Request('POST', Uri.parse('$serverOrigin/api/chat'))
          ..headers['content-type'] = 'application/json'
          ..headers['authorization'] = 'Bearer ${request.token}'
          ..body = jsonEncode(request.toJson());

    final http.StreamedResponse response;
    try {
      response = await c.send(req);
    } catch (error) {
      yield ErrorEvent('$error');
      return;
    }

    if (response.statusCode == 401) {
      try {
        await response.stream.drain<void>();
      } catch (_) {
        // The expiry is all the caller needs.
      }
      yield const AuthExpiredEvent();
      return;
    }

    if (response.statusCode != 200) {
      String message = 'the server refused the turn (${response.statusCode})';
      try {
        final String body = await response.stream.bytesToString();
        final Object? parsed = jsonDecode(body);
        if (parsed is Map && parsed['detail'] is String) {
          message = parsed['detail'] as String;
        }
      } catch (_) {
        // The status is all there is.
      }
      yield ErrorEvent(message);
      return;
    }

    try {
      final Stream<String> text = response.stream.transform(
        const Utf8Decoder(allowMalformed: true),
      );
      String pending = '';
      await for (final String chunk in text) {
        pending += chunk;
        int split = pending.indexOf('\n\n');
        while (split >= 0) {
          final String frame = pending.substring(0, split);
          pending = pending.substring(split + 2);
          for (final String line in frame.split('\n')) {
            if (!line.startsWith('data: ')) continue;
            try {
              final Object? decoded = jsonDecode(line.substring(6));
              if (decoded is Map) {
                final ChatEvent? event = ChatEvent.fromJson(
                  decoded.cast<String, Object?>(),
                );
                if (event != null) yield event;
              }
            } catch (_) {
              // A frame that is not JSON is dropped, not guessed at.
            }
          }
          split = pending.indexOf('\n\n');
        }
      }
    } catch (error) {
      // A stream that breaks mid-turn is an error event, not an exception.
      yield ErrorEvent('$error');
    }
  } finally {
    if (client == null) c.close();
  }
}
