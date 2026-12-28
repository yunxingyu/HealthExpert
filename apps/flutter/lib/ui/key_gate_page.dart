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
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.meta.name,
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  '输入 DeepSeek API Key，或者用脚本模式体验（无需 Key、无需网络）。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _key,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'DeepSeek API Key',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: _submit, child: const Text('使用 Key')),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => widget.onKey('scripted'),
                  child: const Text('脚本模式'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
