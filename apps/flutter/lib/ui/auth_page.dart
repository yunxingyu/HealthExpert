import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';

/// Where the app signs a person in, or creates their account.
///
/// Mirrors the web's `LoginPage`: the same card swaps between login and
/// registration without leaving the page, and every failure the server can
/// report becomes a sentence the person can act on.
class AuthPage extends StatefulWidget {
  const AuthPage({
    super.key,
    required this.meta,
    required this.onLogin,
    required this.onRegister,
    required this.onAuthenticated,
  });

  final Meta meta;
  final Future<AuthResult> Function(String username, String password) onLogin;
  final Future<AuthResult> Function(
    String username,
    String password,
    String? displayName,
  )
  onRegister;
  final void Function(AuthResult result) onAuthenticated;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _displayName = TextEditingController();
  bool _registerMode = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _displayName.dispose();
    super.dispose();
  }

  void _toggleMode() {
    if (_busy) return;
    setState(() {
      _registerMode = !_registerMode;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String username = _username.text.trim();
    final String password = _password.text;
    if (username.isEmpty || password.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final AuthResult result;
      if (_registerMode) {
        final String display = _displayName.text.trim();
        result = await widget.onRegister(
          username,
          password,
          display.isEmpty ? null : display,
        );
      } else {
        result = await widget.onLogin(username, password);
      }
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onAuthenticated(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _messageFor(error);
      });
    }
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
    final Color accent = theme.colorScheme.primary;
    final bool isRegister = _registerMode;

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
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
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
                        const SizedBox(height: 12),
                        Text(
                          'AI 健康管家',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 6),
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
                        const SizedBox(height: 8),
                        Text(
                          isRegister
                              ? '创建一个账号，开始记录你的健康。'
                              : '登录你的账号，继续与健康管家对话。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.6,
                            color: inkMuted,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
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
                                isRegister ? '创建账号' : '登录',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isRegister
                                    ? '选一个用户名，设置至少 6 位密码。'
                                    : '使用你的用户名和密码登录。',
                                style: TextStyle(fontSize: 13, color: inkMuted),
                              ),
                              const SizedBox(height: 16),
                              TextField(
                                key: const Key('auth-username'),
                                controller: _username,
                                enabled: !_busy,
                                autocorrect: false,
                                enableSuggestions: false,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: '用户名',
                                  hintText: '请输入用户名',
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('auth-password'),
                                controller: _password,
                                enabled: !_busy,
                                obscureText: true,
                                textInputAction: TextInputAction.done,
                                decoration: InputDecoration(
                                  labelText: '密码',
                                  hintText: isRegister ? '至少 6 位密码' : '请输入密码',
                                ),
                                onSubmitted: (_) => _submit(),
                              ),
                              if (isRegister) ...[
                                const SizedBox(height: 10),
                                TextField(
                                  key: const Key('auth-display-name'),
                                  controller: _displayName,
                                  enabled: !_busy,
                                  textInputAction: TextInputAction.done,
                                  decoration: const InputDecoration(
                                    labelText: '昵称（可选）',
                                    hintText: '怎么称呼你',
                                  ),
                                  onSubmitted: (_) => _submit(),
                                ),
                              ],
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.errorContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 1),
                                        child: Icon(
                                          Icons.error_outline_rounded,
                                          size: 15,
                                          color: theme.colorScheme.error,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          _error!,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.4,
                                            fontWeight: FontWeight.w600,
                                            color: theme.colorScheme.error,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: FilledButton(
                                  key: const Key('auth-submit'),
                                  onPressed: _busy ? null : _submit,
                                  child: _busy
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: theme
                                                    .colorScheme
                                                    .onPrimary,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            const Text('请稍候…'),
                                          ],
                                        )
                                      : Text(isRegister ? '注册' : '登录'),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Center(
                                child: TextButton(
                                  key: const Key('auth-toggle'),
                                  onPressed: _busy ? null : _toggleMode,
                                  child: Text(
                                    isRegister ? '已有账号？去登录' : '还没有账号？注册',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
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
                                      '登录后，DeepSeek Key 会按账号保存在本机。',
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

/// Turns a failed login or registration into what the card shows.
String _messageFor(Object error) {
  if (error is! ApiException) return '无法连接服务器，请稍后重试';
  if (error.statusCode == 401) return '用户名或密码错误';
  if (error.statusCode == 403) {
    if (error.message == 'Account disabled') return '账号已被禁用，请联系管理员';
    if (error.message == 'Account deleted') return '账号已被删除';
    return error.message;
  }
  if (error.statusCode == 429) return '登录失败次数过多，请稍后再试';
  if (error.statusCode == 409) return '用户名已存在';
  return error.message;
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
