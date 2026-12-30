import 'dart:async';

import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agent.dart';
import 'api.dart';
import 'surfaces.dart';
import 'ui/auth_page.dart';
import 'ui/chat_page.dart';
import 'ui/key_gate_page.dart';

/// Where the session token is kept between visits.
const String _tokenStorage = 'health-expert:token';

/// Where an account's DeepSeek key is kept between visits.
String _keyStorageFor(String userId) => 'health-expert:key:$userId';

void main() {
  runApp(const HealthExpertRoot());
}

/// The app: loads the server's meta and the kept session, then shows the
/// login page, the key gate or the conversation.
class HealthExpertRoot extends StatefulWidget {
  const HealthExpertRoot({super.key});

  @override
  State<HealthExpertRoot> createState() => _HealthExpertRootState();
}

class _HealthExpertRootState extends State<HealthExpertRoot> {
  Meta? _meta;
  String _token = '';
  User? _user;
  String _key = '';
  Surfaces? _surfaces;
  Agent? _agent;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  Future<void> _boot() async {
    try {
      final Meta meta = await loadMeta();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      String token = prefs.getString(_tokenStorage) ?? '';
      User? user;
      if (token.isNotEmpty) {
        try {
          user = await fetchMe(token);
        } on ApiException catch (error) {
          // Only a refused session is forgotten; an unreachable server keeps
          // the token so the next launch can try again.
          if (error.statusCode == 401 || error.statusCode == 403) {
            await prefs.remove(_tokenStorage);
            token = '';
          } else {
            rethrow;
          }
        }
      }
      final String key = user == null
          ? ''
          : prefs.getString(_keyStorageFor(user.id)) ?? '';
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _token = token;
        _user = user;
        _key = key;
      });
      if (user != null && (meta.keyProvided || key.isNotEmpty)) {
        await _open(key);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    }
  }

  Future<void> _open(String key) async {
    final String token = _token;
    final String? userId = _user?.id;
    final Meta? meta = _meta;
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: key,
      token: token,
      model: meta?.defaultModel,
      // An agent belongs to the session that opened it: a sign-out or a new
      // sign-in while its stream is still running must not clear the new
      // session when the old stream finally reports an expired token.
      onAuthExpired: () {
        if (_token == token && _user?.id == userId) {
          unawaited(_onAuthExpired());
        }
      },
    );
    if (!mounted) return;
    // The session may have ended while the surfaces were loading.
    if (_token != token || _user?.id != userId) return;
    setState(() {
      _surfaces = surfaces;
      _agent = agent;
    });
  }

  Future<void> _onAuthenticated(AuthResult result) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenStorage, result.token);
    final String key = prefs.getString(_keyStorageFor(result.user.id)) ?? '';
    if (!mounted) return;
    setState(() {
      _token = result.token;
      _user = result.user;
      _key = key;
      _surfaces = null;
      _agent = null;
      _error = null;
    });
    final Meta? meta = _meta;
    if (meta != null && (meta.keyProvided || key.isNotEmpty)) {
      await _open(key);
    }
  }

  Future<void> _onKey(String key) async {
    final User? user = _user;
    if (user == null) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStorageFor(user.id), key);
    if (!mounted) return;
    setState(() => _key = key);
    await _open(key);
  }

  void _reset() {
    _agent?.reset();
  }

  /// Forgets this account's stored key and returns to the key gate.
  Future<void> _onChangeKey() async {
    final User? user = _user;
    if (user == null) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyStorageFor(user.id));
    if (!mounted) return;
    setState(() {
      _key = '';
      _surfaces = null;
      _agent = null;
    });
  }

  Future<void> _changeMembership(String code) async {
    final User updated = await updateMyMembership(_token, code);
    if (!mounted) return;
    setState(() => _user = updated);
  }

  /// Clears the session and returns to the login page. The account's stored
  /// DeepSeek key is kept, so signing back in does not ask for it again.
  Future<void> _clearSession() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenStorage);
    if (!mounted) return;
    setState(() {
      _token = '';
      _user = null;
      _key = '';
      _surfaces = null;
      _agent = null;
    });
  }

  Future<void> _onAuthExpired() => _clearSession();

  Future<void> _logout() => _clearSession();

  @override
  Widget build(BuildContext context) {
    final Meta? meta = _meta;
    final User? user = _user;
    final Agent? agent = _agent;
    final Surfaces? surfaces = _surfaces;

    final Widget home;
    if (_error != null) {
      home = _Splash(
        message: '连接服务器失败',
        detail: '$_error',
        showProgress: false,
      );
    } else if (meta == null) {
      home = const _Splash(message: '正在连接 HealthExpert…');
    } else if (user == null || _token.isEmpty) {
      home = AuthPage(
        meta: meta,
        onLogin: login,
        onRegister: (username, password, displayName) =>
            register(username, password, displayName: displayName),
        onAuthenticated: _onAuthenticated,
      );
    } else if (!meta.keyProvided && _key.isEmpty) {
      home = KeyGatePage(meta: meta, onKey: (key) => unawaited(_onKey(key)));
    } else if (agent == null || surfaces == null) {
      home = const _Splash(message: '正在准备你的健康面板…');
    } else {
      home = ChatPage(
        agent: agent,
        surfaces: surfaces,
        openers: meta.openers,
        onReset: _reset,
        onChangeKey: () => unawaited(_onChangeKey()),
        user: user,
        membershipLevels: meta.membershipLevels,
        onChangeMembership: _changeMembership,
        onLogout: () => unawaited(_logout()),
      );
    }

    return MaterialApp(
      title: meta?.name ?? 'HealthExpert',
      theme: HealthTheme.light,
      darkTheme: HealthTheme.dark,
      home: home,
    );
  }
}

/// A calm loading / error screen: the heartbeat tile over a soft wash.
class _Splash extends StatelessWidget {
  const _Splash({
    required this.message,
    this.detail,
    this.showProgress = true,
  });

  final String message;
  final String? detail;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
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
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: HealthGradients.accent(theme.brightness),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.28),
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.monitor_heart_rounded,
                  size: 32,
                  color: isDark ? HealthColors.accentInkDark : Colors.white,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: inkMuted,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    detail!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.5,
                      color: inkMuted.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
              if (showProgress) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
