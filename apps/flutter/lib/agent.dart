import 'dart:async';
import 'dart:math';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:flutter/foundation.dart';

import 'api.dart';
import 'surfaces.dart';

/// What a [ChatEntry] is.
enum ChatEntryKind {
  /// Text the user typed.
  user,

  /// What the model said — text and the surface it drew.
  model,

  /// The tool calls of the turn.
  tool,

  /// Something the client itself reports.
  system,
}

/// One call the model made during a turn.
class ToolRecord {
  ToolRecord({required this.name, required this.input});

  final String name;
  final Object? input;
  Object? result;
  bool? isError;
}

/// One entry of the transcript.
class ChatEntry {
  ChatEntry({
    required this.kind,
    this.text = '',
    List<String>? surfaceIds,
    this.answered = false,
    List<ToolRecord>? tools,
  }) : surfaceIds = surfaceIds ?? [],
       tools = tools ?? [];

  final ChatEntryKind kind;

  /// The entry's text, which grows while the model streams it.
  String text;

  /// The inline surfaces this entry shows, in the order they first arrived.
  /// A standing surface (`home`) is not listed: it lives on its own.
  final List<String> surfaceIds;

  /// Whether this turn is finished.
  bool answered;

  final List<ToolRecord> tools;
}

/// Sends one turn's request and returns its events.
typedef ChatRunner = Future<Stream<ChatEvent>> Function(ChatRequest request);

/// One conversation with the agent: the turn state machine.
///
/// Mirrors `apps/web/src/useAgent.ts`. The server owns the health record; the
/// client carries it back with every request (`resume`), so any instance can
/// answer the next turn, and mirrors it for the header.
class Agent extends ChangeNotifier {
  Agent({
    required this._surfaces,
    required this._apiKey,
    required this._token,
    this._onAuthExpired,
    this._model,
    ChatRunner? run,
  }) : _run = run ?? _defaultRun {
    // Presses are turns too: the SDK reports them, the server answers them.
    _surfaces.onOutbound = () {
      if (streaming) {
        // A press while a turn is in flight is ignored, not queued for the
        // next one (the web's busy guard drops it the same way).
        _surfaces.takeOutbound();
        return;
      }
      unawaited(send());
    };
  }

  final Surfaces _surfaces;
  final String _apiKey;
  final String _token;
  final void Function()? _onAuthExpired;
  final String? _model;
  final ChatRunner _run;

  /// The session the server holds; set from its `session` event.
  String sessionId = _newSessionId();

  /// The conversation as the user sees it.
  final List<ChatEntry> entries = [];

  /// The latest health record the server reported.
  Map<String, Object?> health = {};

  /// Whether a turn is in flight.
  bool streaming = false;

  /// How many turns have completed.
  int turns = 0;

  /// Token usage accumulated over the conversation.
  int inputTokens = 0;
  int outputTokens = 0;
  int cacheReadTokens = 0;

  /// Surfaces already shown in the transcript, so an update for one never
  /// re-attaches it to a later turn (the web's `isShown`).
  final Set<String> _shown = {};

  /// Sends a turn: [message] when the user typed, or whatever renderer
  /// messages the SDK queued (a press). Ignored while a turn is in flight.
  Future<void> send({String? message}) async {
    if (streaming) return;
    streaming = true;

    final String? said = message?.trim();
    if (said != null && said.isNotEmpty) {
      entries.add(ChatEntry(kind: ChatEntryKind.user, text: said));
    }
    final ChatEntry reply = ChatEntry(kind: ChatEntryKind.model);
    entries.add(reply);
    notifyListeners();

    final List<RendererToAgentMessage> outbound = _surfaces.takeOutbound();
    final ChatRequest request = ChatRequest(
      sessionId: sessionId,
      apiKey: _apiKey,
      token: _token,
      message: message,
      model: _model,
      a2ui: outbound.isEmpty
          ? null
          : RendererToAgentMessagePayload(outbound).toJsonList(),
      metadata: _surfaces.metadata(),
      surfaces: _surfaces.ids(),
      client: {'today': _today()},
      resume: {'health': health},
    );

    try {
      final Stream<ChatEvent> events = await _run(request);
      await for (final ChatEvent event in events) {
        _apply(event, reply);
        notifyListeners();
      }
    } catch (error) {
      reply.text = reply.text.isEmpty ? '$error' : '${reply.text}\n$error';
    } finally {
      streaming = false;
      turns += 1;
      notifyListeners();
    }
  }

  /// Begins a fresh conversation: no surfaces, no record, a new session.
  void reset() {
    _surfaces.clear();
    _shown.clear();
    sessionId = _newSessionId();
    entries.clear();
    health = {};
    turns = 0;
    inputTokens = 0;
    outputTokens = 0;
    cacheReadTokens = 0;
    streaming = false;
    notifyListeners();
  }

  void _apply(ChatEvent event, ChatEntry reply) {
    switch (event) {
      case SessionEvent(:final sessionId):
        this.sessionId = sessionId;
      case TextEvent(:final delta):
        reply.text += delta;
      case UiEvent(:final messages, :final surfaceId):
        _surfaces.apply(messages);
        // A turn may draw several surfaces (an inline card, then the standing
        // home panel). Show each inline surface once, in its own turn.
        if (surfaceId != null &&
            surfaceId.isNotEmpty &&
            surfaceId != 'home' &&
            _shown.add(surfaceId)) {
          reply.surfaceIds.add(surfaceId);
        }
      case ToolEvent(:final name, :final input):
        reply.tools.add(ToolRecord(name: name, input: input));
      case ToolResultEvent(:final name, :final result, :final isError):
        for (final ToolRecord tool in reply.tools) {
          if (tool.name == name && tool.result == null) {
            tool.result = result;
            tool.isError = isError;
            break;
          }
        }
      case UsageEvent():
        inputTokens += event.inputTokens;
        outputTokens += event.outputTokens;
        cacheReadTokens += event.cacheReadTokens;
      case HealthEvent(:final health):
        this.health = health;
      case ResumeEvent(:final health):
        this.health = health;
      case AuthExpiredEvent():
        _onAuthExpired?.call();
        reply.text = reply.text.isEmpty
            ? '登录已过期，请重新登录'
            : '${reply.text}\n登录已过期，请重新登录';
        reply.answered = true;
      case ErrorEvent(:final message):
        reply.text = reply.text.isEmpty ? message : '${reply.text}\n$message';
      case DoneEvent():
        reply.answered = true;
      case RetryEvent():
      case TimingEvent():
      case WarningEvent():
      case UiErrorEvent():
        break;
    }
  }
}

Future<Stream<ChatEvent>> _defaultRun(ChatRequest request) async =>
    chat(request);

String _newSessionId() {
  final Random random = Random();
  final String hex = List.generate(
    12,
    (_) => random.nextInt(16).toRadixString(16),
  ).join();
  return 's-$hex';
}

String _today() => DateTime.now().toIso8601String().substring(0, 10);
