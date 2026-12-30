import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';

/// Where the app asks for a DeepSeek API key — or the scripted mode, which
/// needs no key and no network.
class KeyGatePage extends StatefulWidget {
  const KeyGatePage({super.key, required this.meta, required this.onKey});

  final Meta meta;
  final void Function(String key) onKey;

  @override
  State<KeyGatePage> createState() => _KeyGatePageState();
}

class _KeyGatePageState extends State<KeyGatePage> {
  final TextEditingController _key = TextEditingController();

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  void _submit() {
    final String key = _key.text.trim();
    if (key.isEmpty) return;
    widget.onKey(key);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color inkFaint = isDark
        ? HealthColors.inkFaintDark
        : HealthColors.inkFaint;
    final Color line = isDark ? HealthColors.lineDark : HealthColors.line;
    final Color accent = theme.colorScheme.primary;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [
                    Color(0xFF081410),
                    Color(0xFF0A1C16),
                    Color(0xFF08120F),
                  ]
                : const [
                    Color(0xFFF2F7F4),
                    Color(0xFFEBF5EE),
                    Color(0xFFF6F1E9),
                  ],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -90,
              left: -60,
              child: _Glow(
                size: 260,
                color: accent.withValues(alpha: isDark ? 0.18 : 0.2),
              ),
            ),
            Positioned(
              top: 60,
              right: -90,
              child: _Glow(
                size: 280,
                color: HealthColors.adviceWater.withValues(
                  alpha: isDark ? 0.14 : 0.16,
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: HealthGradients.accent(
                                theme.brightness,
                              ),
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.3),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.monitor_heart_rounded,
                              size: 28,
                              color: isDark
                                  ? HealthColors.accentInkDark
                                  : Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'AI 健康管家',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.meta.name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.9,
                            height: 1.1,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '记录步数、分析睡眠、管理目标——每一次回答，都会长成看得见、点得动的健康界面。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.65,
                            color: inkMuted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _FeatureChip(
                              icon: Icons.directions_walk_rounded,
                              label: '一句话记录',
                            ),
                            _FeatureChip(
                              icon: Icons.bedtime_rounded,
                              label: '睡眠洞察',
                            ),
                            _FeatureChip(
                              icon: Icons.track_changes_rounded,
                              label: '目标进度',
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                          decoration: BoxDecoration(
                            color: isDark
                                ? HealthColors.surfaceDark.withValues(
                                    alpha: 0.92,
                                  )
                                : Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.white,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: ink.withValues(
                                  alpha: isDark ? 0.35 : 0.1,
                                ),
                                blurRadius: 34,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '开始体验',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '连接 DeepSeek，或者先用脚本模式逛逛。',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: inkMuted,
                                ),
                              ),
                              const SizedBox(height: 18),
                              TextField(
                                controller: _key,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'DeepSeek API Key',
                                  hintText: 'sk-…',
                                ),
                                onSubmitted: (_) => _submit(),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: FilledButton(
                                  onPressed: _submit,
                                  child: const Text('使用 Key'),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(child: Divider(color: line)),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Text(
                                      '或者',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: inkFaint,
                                      ),
                                    ),
                                  ),
                                  Expanded(child: Divider(color: line)),
                                ],
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      widget.onKey('scripted'),
                                  icon: const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('脚本模式'),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.lock_outline_rounded,
                                      size: 13,
                                      color: inkFaint,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Key 只存在你的浏览器里，随每次请求发送，服务器不保存。',
                                      style: TextStyle(
                                        fontSize: 11,
                                        height: 1.5,
                                        color: inkFaint,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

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

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}
