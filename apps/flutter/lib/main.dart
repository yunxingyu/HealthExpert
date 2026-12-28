import 'dart:async';

import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agent.dart';
import 'api.dart';
import 'surfaces.dart';
import 'ui/chat_page.dart';
import 'ui/key_gate_page.dart';

/// Where the key is kept between visits.
const String _keyStorage = 'health-expert:key';

void main() {
  runApp(const HealthExpertRoot());
}

/// The app: loads the server's meta and the kept key, then shows the key
/// gate or the conversation.
class HealthExpertRoot extends StatefulWidget {
  const HealthExpertRoot({super.key});

  @override
  State<HealthExpertRoot> createState() => _HealthExpertRootState();
}

class _HealthExpertRootState extends State<HealthExpertRoot> {
  Meta? _meta;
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
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String key = prefs.getString(_keyStorage) ?? '';
      final Meta meta = await loadMeta();
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _key = key;
      });
      if (meta.keyProvided || key.isNotEmpty) {
        await _open(key);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    }
  }

  Future<void> _open(String key) async {
    final Surfaces surfaces = await Surfaces.load();
    final Agent agent = Agent(
      surfaces: surfaces,
      apiKey: key,
      model: _meta?.defaultModel,
    );
    if (!mounted) return;
    setState(() {
      _surfaces = surfaces;
      _agent = agent;
    });
  }

  Future<void> _onKey(String key) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStorage, key);
    if (!mounted) return;
    setState(() => _key = key);
    await _open(key);
  }

  void _reset() {
    _agent?.reset();
  }

  /// Forgets the stored key and returns to the key gate.
  Future<void> _onChangeKey() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyStorage);
    if (!mounted) return;
    setState(() {
      _key = '';
      _surfaces = null;
      _agent = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Meta? meta = _meta;
    final Agent? agent = _agent;
    final Surfaces? surfaces = _surfaces;

    final Widget home;
    if (_error != null) {
      home = Scaffold(body: Center(child: Text('连接服务器失败：$_error')));
    } else if (meta == null) {
      home = const Scaffold(body: Center(child: Text('正在连接 HealthExpert…')));
    } else if (!meta.keyProvided && _key.isEmpty) {
      home = KeyGatePage(meta: meta, onKey: (key) => unawaited(_onKey(key)));
    } else if (agent == null || surfaces == null) {
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else {
      home = ChatPage(
        agent: agent,
        surfaces: surfaces,
        onReset: _reset,
        onChangeKey: () => unawaited(_onChangeKey()),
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
