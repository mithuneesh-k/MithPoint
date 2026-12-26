import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/services/ai_service.dart';
import '../../more/presentation/settings_screen.dart';

final aiServiceProvider = Provider<AiService>((ref) {
  return AiService(prefs: ref.watch(sharedPreferencesProvider));
});

class AiAssistantSheet extends ConsumerStatefulWidget {
  const AiAssistantSheet({
    super.key,
    required this.title,
    required this.contextData,
    required this.defaultPrompt,
    this.onInsertText,
  });

  final String title;
  final String contextData;
  final String defaultPrompt;
  final ValueChanged<String>? onInsertText;

  @override
  ConsumerState<AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends ConsumerState<AiAssistantSheet> {
  late TextEditingController _promptCtrl;
  String _output = '';
  String? _error;
  bool _loading = false;
  AiConfig? _config;

  @override
  void initState() {
    super.initState();
    _promptCtrl = TextEditingController(text: widget.defaultPrompt);
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final cfg = await ref.read(aiServiceProvider).loadConfig();
    if (mounted) {
      setState(() => _config = cfg);
      if (cfg.hasApiKey) {
        _generate();
      }
    }
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_promptCtrl.text.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(aiServiceProvider).generateText(
            systemPrompt:
                'You are Mitty, MithOS personal AI assistant — concise, practical, and grounded in the user data without inventing facts.',
            userPrompt:
                'Context:\n${widget.contextData}\n\nRequest:\n${_promptCtrl.text.trim()}',
          );
      if (mounted) setState(() => _output = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.sparkles, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'AI Settings',
                  icon: const Icon(LucideIcons.settings),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    );
                    await _loadConfig();
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_config != null && !_config!.hasApiKey)
              Card(
                color: cs.secondaryContainer.withValues(alpha: 0.6),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Connect Your AI API Key',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Paste your Gemini, OpenAI, or Claude API key in Settings → Mitty (AI Assistant) to generate reflections and insights.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const SettingsScreen()),
                          );
                          await _loadConfig();
                        },
                        icon: const Icon(LucideIcons.key_round, size: 16),
                        label: const Text('Add API Key in Settings'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              TextField(
                controller: _promptCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Ask Mitty',
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _loading ? null : _generate,
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(LucideIcons.sparkles, size: 18),
                label: Text(_loading ? 'Generating...' : 'Generate'),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: cs.error, fontSize: 13)),
            ],
            if (_output.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: SelectableText(
                    _output,
                    style: const TextStyle(height: 1.45),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _output));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied AI response')),
                      );
                    },
                    icon: const Icon(LucideIcons.copy, size: 16),
                    label: const Text('Copy'),
                  ),
                  if (widget.onInsertText != null) ...[
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        widget.onInsertText!(_output);
                        Navigator.pop(context);
                      },
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('Add to Journal'),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
