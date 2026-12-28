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
    this.surfaceId,
    this.answered = false,
    List<ToolRecord>? tools,
  }) : tools = tools ?? [];

  final ChatEntryKind kind;

  /// The entry's text, which grows while the model streams it.
  String text;

  /// The surface drawn by this entry, if any.
  String? surfaceId;

  /// Whether this turn is finished; an answered surface is a record of the
  /// answer and no longer interactive.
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
    this._model,
    ChatRunner? run,
  }) : _run = run ?? _defaultRun {
    // Presses are turns too: the SDK reports them, the server answers them.
    _surfaces.onOutbound = () {
      if (!streaming) unawaited(send());
    };
  }

  final Surfaces _surfaces;
  final String _apiKey;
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
        if (surfaceId != null && surfaceId.isNotEmpty) {
          reply.surfaceId = surfaceId;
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
