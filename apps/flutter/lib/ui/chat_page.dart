import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../agent.dart';
import '../surfaces.dart';
import 'health_surface.dart';

/// The conversation: the standing home panel above it, the turns in order,
/// and a composer at the bottom.
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.agent,
    required this.surfaces,
    required this.onReset,
    required this.onChangeKey,
  });

  final Agent agent;
  final Surfaces surfaces;
  final VoidCallback onReset;

  /// Clears the stored API key and returns to the key gate.
  final VoidCallback onChangeKey;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final String text = _input.text.trim();
    if (text.isEmpty || widget.agent.streaming) return;
    _input.clear();
    unawaited(widget.agent.send(message: text));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HealthExpert'),
        actions: [
          IconButton(
            tooltip: '换一个 API Key',
            icon: const Icon(Icons.key),
            onPressed: widget.onChangeKey,
          ),
          IconButton(
            tooltip: '重新开始',
            icon: const Icon(Icons.refresh),
            onPressed: widget.onReset,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.agent,
        builder: (context, _) {
          final Agent agent = widget.agent;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: HealthSurface(
                  surfaces: widget.surfaces,
                  surfaceId: 'home',
                ),
              ),
              if (agent.streaming) const LinearProgressIndicator(),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    for (final ChatEntry entry in agent.entries)
                      _EntryView(entry: entry, surfaces: widget.surfaces),
                  ],
                ),
              ),
              _composer(context, agent),
            ],
          );
        },
      ),
    );
  }

  Widget _composer(BuildContext context, Agent agent) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                enabled: !agent.streaming,
                decoration: const InputDecoration(
                  hintText: '告诉我今天的步数、昨晚的睡眠，或者问我要点建议…',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: agent.streaming ? null : _send,
              child: const Text('发送'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  const _EntryView({required this.entry, required this.surfaces});

  final ChatEntry entry;
  final Surfaces surfaces;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    switch (entry.kind) {
      case ChatEntryKind.user:
        return Align(
          alignment: Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(entry.text),
          ),
        );
      case ChatEntryKind.model:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (entry.text.isNotEmpty) MarkdownBody(data: entry.text),
            for (final String surfaceId in entry.surfaceIds)
              HealthSurface(surfaces: surfaces, surfaceId: surfaceId),
          ],
        );
      case ChatEntryKind.tool:
      case ChatEntryKind.system:
        return Text(entry.text, style: theme.textTheme.bodySmall);
    }
  }
}
