import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';

import '../agent.dart';
import '../api.dart';
import '../surfaces.dart';
import 'health_surface.dart';

/// The conversation: the standing home panel above it, the turns in order,
/// and a composer pinned at the bottom.
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.agent,
    required this.surfaces,
    required this.onReset,
    required this.onChangeKey,
    required this.user,
    required this.membershipLevels,
    required this.onChangeMembership,
    required this.onLogout,
    this.openers = const [],
  });

  final Agent agent;
  final Surfaces surfaces;
  final VoidCallback onReset;

  /// Clears the stored API key and returns to the key gate.
  final VoidCallback onChangeKey;

  /// The signed-in account.
  final User user;

  /// The membership tiers the server offers, lowest rank first.
  final List<MembershipLevel> membershipLevels;

  /// Switches the signed-in account to another membership level.
  final Future<void> Function(String code) onChangeMembership;

  /// Signs the account out and returns to the login page.
  final VoidCallback onLogout;

  /// Suggestions offered when the conversation is empty.
  final List<String> openers;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// Whether the view should follow new content. Scrolling up to read turns
  /// it off until the person comes back to the bottom (or sends a message).
  bool _stickToBottom = true;

  @override
  void initState() {
    super.initState();
    widget.agent.addListener(_onAgentChanged);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.agent.removeListener(_onAgentChanged);
    _scroll.removeListener(_onScroll);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final ScrollPosition position = _scroll.position;
    _stickToBottom = position.maxScrollExtent - position.pixels < 80;
  }

  /// Keep the newest turn in view as the answer streams and grows.
  void _onAgentChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || !_stickToBottom) return;
      final ScrollPosition position = _scroll.position;
      if (position.maxScrollExtent <= 0) return;
      if ((position.pixels - position.maxScrollExtent).abs() < 4) return;
      _scroll.animateTo(
        position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _send() {
    final String text = _input.text.trim();
    if (text.isEmpty || widget.agent.streaming) return;
    _input.clear();
    _stickToBottom = true;
    unawaited(widget.agent.send(message: text));
  }

  void _pick(String text) {
    if (widget.agent.streaming) return;
    _stickToBottom = true;
    unawaited(widget.agent.send(message: text));
  }

  Color _lineColor(Brightness brightness) =>
      brightness == Brightness.dark ? HealthColors.lineDark : HealthColors.line;

  Color _inkColor(Brightness brightness) =>
      brightness == Brightness.dark ? HealthColors.inkDark : HealthColors.ink;

  String _membershipLabel(String code) {
    for (final MembershipLevel level in widget.membershipLevels) {
      if (level.code == code) return level.label;
    }
    return code;
  }

  Future<void> _onAccountSelected(String value) async {
    if (value == 'logout') {
      widget.onLogout();
      return;
    }
    if (!value.startsWith('level:')) return;
    final String code = value.substring('level:'.length);
    try {
      await widget.onChangeMembership(code);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Widget _accountMenu(ThemeData theme) {
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = _inkColor(theme.brightness);
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final String current = widget.user.membershipLevel;
    return PopupMenuButton<String>(
      tooltip: '账号',
      position: PopupMenuPosition.under,
      color: isDark ? HealthColors.surfaceDark : Colors.white,
      onSelected: (value) => unawaited(_onAccountSelected(value)),
      itemBuilder: (BuildContext context) => [
        for (final MembershipLevel option in widget.membershipLevels)
          PopupMenuItem<String>(
            key: Key('level:${option.code}'),
            value: 'level:${option.code}',
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  child: option.code == current
                      ? Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: theme.colorScheme.primary,
                        )
                      : null,
                ),
                const SizedBox(width: 6),
                Text(
                  option.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: option.code == current
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        if (widget.membershipLevels.isNotEmpty) const PopupMenuDivider(),
        PopupMenuItem<String>(
          key: const Key('logout'),
          value: 'logout',
          child: Row(
            children: [
              SizedBox(
                width: 20,
                child: Icon(
                  Icons.logout_rounded,
                  size: 16,
                  color: inkMuted,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '退出登录',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                gradient: HealthGradients.accent(theme.brightness),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_rounded,
                size: 17,
                color: isDark ? HealthColors.accentInkDark : Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                widget.user.username,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                _membershipLabel(current),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            Icon(Icons.arrow_drop_down_rounded, size: 18, color: inkMuted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = _inkColor(theme.brightness);
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color inkFaint = isDark
        ? HealthColors.inkFaintDark
        : HealthColors.inkFaint;
    final Color surface = isDark
        ? HealthColors.surfaceDark
        : HealthColors.surface;
    final Color line = _lineColor(theme.brightness);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 62,
        titleSpacing: 16,
        title: Row(
          children: [
            _BrandMark(brightness: theme.brightness, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'HealthExpert',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: ink,
                    ),
                  ),
                  Text(
                    'AI 健康管家 · 界面由模型逐回合生成',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: inkFaint),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '换一个 API Key',
            icon: const Icon(Icons.key_rounded),
            color: inkMuted,
            onPressed: widget.onChangeKey,
          ),
          IconButton(
            tooltip: '重新开始',
            icon: const Icon(Icons.refresh_rounded),
            color: inkMuted,
            onPressed: widget.onReset,
          ),
          _accountMenu(theme),
          const SizedBox(width: 4),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.agent,
        builder: (context, _) {
          final Agent agent = widget.agent;
          final bool hasHome = widget.surfaces.has('home');
          final bool lastHasContent =
              agent.entries.isNotEmpty &&
              (agent.entries.last.text.isNotEmpty ||
                  agent.entries.last.surfaceIds.isNotEmpty ||
                  agent.entries.last.tools.isNotEmpty);
          final bool showThinking = agent.streaming && !lastHasContent;

          return Container(
            decoration: BoxDecoration(
              gradient: _pageGradient(theme.brightness),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -70,
                  left: -50,
                  child: _AmbientGlow(
                    size: 240,
                    color: (isDark
                            ? HealthColors.accentDark
                            : HealthColors.accent)
                        .withValues(alpha: isDark ? 0.16 : 0.2),
                  ),
                ),
                Positioned(
                  top: 80,
                  right: -70,
                  child: _AmbientGlow(
                    size: 250,
                    color: HealthColors.adviceWater.withValues(
                      alpha: isDark ? 0.14 : 0.16,
                    ),
                  ),
                ),
                Column(
                  children: [
                    Expanded(
                      child: ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                        children: [
                          if (agent.entries.isEmpty) ...[
                            _EmptyConversation(
                              openers: widget.openers,
                              onPick: _pick,
                            ),
                            if (hasHome)
                              Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: _HomePanel(
                                  surfaces: widget.surfaces,
                                  hasHome: true,
                                ),
                              ),
                          ] else ...[
                            _HomePanel(
                              surfaces: widget.surfaces,
                              hasHome: hasHome,
                            ),
                            if (agent.streaming && showThinking)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    minHeight: 3,
                                    backgroundColor: theme.colorScheme.primary
                                        .withValues(alpha: 0.12),
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            for (final ChatEntry entry in agent.entries)
                              _EntryView(
                                entry: entry,
                                surfaces: widget.surfaces,
                              ),
                            if (showThinking)
                              _ThinkingRow(theme: theme),
                          ],
                        ],
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _composer(
                            context,
                            agent,
                            surface: surface,
                            line: line,
                            inkFaint: inkFaint,
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '已记录数据：${_summaryOf(agent.health)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: inkFaint,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${agent.inputTokens} / ${agent.outputTokens} tokens · ${agent.turns} 轮',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: inkFaint,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _composer(
    BuildContext context,
    Agent agent, {
    required Color surface,
    required Color line,
    required Color inkFaint,
  }) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = _inkColor(theme.brightness);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
        decoration: BoxDecoration(
          color: isDark
              ? surface.withValues(alpha: 0.88)
              : Colors.white.withValues(alpha: 0.92),
          border: Border.all(
            color: isDark ? Colors.white.withValues(alpha: 0.1) : line,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: ink.withValues(alpha: isDark ? 0.32 : 0.08),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                enabled: !agent.streaming,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                style: TextStyle(fontSize: 14, color: ink),
                decoration: InputDecoration(
                  hintText: '告诉我今天的步数、昨晚的睡眠，或者问我要点建议…',
                  hintMaxLines: 2,
                  hintStyle: TextStyle(fontSize: 13.5, color: inkFaint),
                  filled: false,
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 6),
            FilledButton(
              onPressed: agent.streaming ? null : _send,
              style: FilledButton.styleFrom(
                minimumSize: const Size(62, 42),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_upward_rounded, size: 16),
                  SizedBox(width: 4),
                  Text('发送'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

LinearGradient _pageGradient(Brightness brightness) => brightness == Brightness.dark
    ? const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF081410), Color(0xFF0A1C16), Color(0xFF08120F)],
      )
    : const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF2F7F4), Color(0xFFECF5F0), Color(0xFFF6F2EA)],
      );

class _AmbientGlow extends StatelessWidget {
  const _AmbientGlow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

/// The gradient heartbeat tile used in the header and beside assistant turns.
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.brightness, this.size = 32});

  final Brightness brightness;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bool isDark = brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: HealthGradients.accent(brightness),
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [
          BoxShadow(
            color: (isDark ? HealthColors.accentDark : HealthColors.accent)
                .withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(
        Icons.monitor_heart_rounded,
        size: size * 0.58,
        color: isDark ? HealthColors.accentInkDark : Colors.white,
      ),
    );
  }
}

class _HomePanel extends StatelessWidget {
  const _HomePanel({required this.surfaces, required this.hasHome});

  final Surfaces surfaces;
  final bool hasHome;

  String get _dateLabel {
    final DateTime now = DateTime.now();
    const List<String> weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return '${now.month}月${now.day}日 · ${weekdays[now.weekday - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color accent = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            isDark
                ? HealthColors.surfaceDark.withValues(alpha: 0.94)
                : Colors.white.withValues(alpha: 0.9),
            isDark
                ? HealthColors.surface2Dark.withValues(alpha: 0.86)
                : Colors.white.withValues(alpha: 0.78),
          ],
        ),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.white,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: ink.withValues(alpha: isDark ? 0.32 : 0.08),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _dateLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: inkMuted,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '实时同步',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (hasHome)
            HealthSurface(surfaces: surfaces, surfaceId: 'home')
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.monitor_heart_outlined,
                      color: accent,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '今日概览',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '告诉我今天的步数或昨晚的睡眠，面板就会长出来。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyConversation extends StatelessWidget {
  const _EmptyConversation({required this.openers, required this.onPick});

  final List<String> openers;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color line = isDark ? HealthColors.lineDark : HealthColors.line;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.white.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : line,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'AI 健康管家 · 随时在线',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '你好，我是 HealthExpert',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              height: 1.15,
              letterSpacing: -1.1,
              color: ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '记录健康数据、分析睡眠、管理目标——界面会随着回答长出来。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, height: 1.6, color: inkMuted),
          ),
          const SizedBox(height: 22),
          for (int i = 0; i < openers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _OpenerCard(
                text: openers[i],
                onTap: () => onPick(openers[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _OpenerCard extends StatelessWidget {
  const _OpenerCard({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  IconData get _icon {
    if (text.contains('睡')) return Icons.bedtime_rounded;
    if (text.contains('目标') || text.contains('设成')) {
      return Icons.track_changes_rounded;
    }
    if (RegExp(r'步|走|跑|运动').hasMatch(text)) {
      return Icons.directions_walk_rounded;
    }
    return Icons.spa_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    final Color inkFaint = isDark
        ? HealthColors.inkFaintDark
        : HealthColors.inkFaint;
    final Color line = isDark ? HealthColors.lineDark : HealthColors.line;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
          decoration: BoxDecoration(
            color: isDark
                ? HealthColors.surfaceDark.withValues(alpha: 0.86)
                : Colors.white.withValues(alpha: 0.88),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : line,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: ink.withValues(alpha: isDark ? 0.25 : 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _icon,
                  size: 19,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_rounded, size: 16, color: inkFaint),
            ],
          ),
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
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color line = isDark ? HealthColors.lineDark : HealthColors.line;
    switch (entry.kind) {
      case ChatEntryKind.user:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.78,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: HealthGradients.accent(theme.brightness),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(6),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.24),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Text(
                  entry.text,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? HealthColors.accentInkDark
                        : HealthColors.accentInk,
                  ),
                ),
              ),
            ),
          ),
        );
      case ChatEntryKind.model:
        if (entry.text.isEmpty &&
            entry.surfaceIds.isEmpty &&
            entry.tools.isEmpty) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? HealthColors.surfaceDark.withValues(alpha: 0.9)
                      : Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : line,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: ink.withValues(alpha: isDark ? 0.25 : 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.monitor_heart_rounded,
                  size: 17,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (entry.text.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: MarkdownBody(data: entry.text),
                      ),
                    for (final String surfaceId in entry.surfaceIds)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: HealthSurface(
                          surfaces: surfaces,
                          surfaceId: surfaceId,
                        ),
                      ),
                    if (entry.tools.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _ToolsStrip(tools: entry.tools, theme: theme),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      case ChatEntryKind.tool:
      case ChatEntryKind.system:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
          child: Text(
            entry.text,
            style: TextStyle(fontSize: 11.5, color: inkMuted),
          ),
        );
    }
  }
}

class _ToolsStrip extends StatelessWidget {
  const _ToolsStrip({required this.tools, required this.theme});

  final List<ToolRecord> tools;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color surface2 = isDark
        ? HealthColors.surface2Dark
        : HealthColors.surface2;
    final Color line = isDark ? HealthColors.lineDark : HealthColors.line;
    final Color surface = isDark
        ? HealthColors.surfaceDark
        : HealthColors.surface;
    return Container(
      decoration: BoxDecoration(
        color: surface.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: line),
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          title: Text(
            '工具调用（${tools.length}）',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: inkMuted,
            ),
          ),
          children: [
            for (final ToolRecord tool in tools)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.name,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: surface2,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${tool.input}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                          color: inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ThinkingRow extends StatelessWidget {
  const _ThinkingRow({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final bool isDark = theme.brightness == Brightness.dark;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color line = isDark ? HealthColors.lineDark : HealthColors.line;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isDark
                  ? HealthColors.surfaceDark.withValues(alpha: 0.9)
                  : Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.08) : line,
              ),
            ),
            child: Icon(
              Icons.monitor_heart_rounded,
              size: 17,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? HealthColors.surfaceDark.withValues(alpha: 0.88)
                  : Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.08) : line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 9),
                Text(
                  '正在思考…',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

String _summaryOf(Map<String, Object?> health) {
  final List<String> said = [];
  for (final String key in const [
    'steps',
    'sleepHours',
    'heartRate',
    'waterCups',
  ]) {
    final Object? value = health[key];
    if (value != null) said.add('$key=$value');
  }
  return said.isEmpty ? '—' : said.join(', ');
}
