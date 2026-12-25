import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

enum AiProviderType {
  gemini('gemini', 'Google Gemini', 'gemini-2.5-flash'),
  openai('openai', 'OpenAI / Compatible', 'gpt-4o-mini'),
  anthropic('anthropic', 'Anthropic Claude', 'claude-3-5-haiku-latest');

  const AiProviderType(this.code, this.label, this.defaultModel);
  final String code;
  final String label;
  final String defaultModel;
}

class AiConfig {
  const AiConfig({
    required this.provider,
    required this.model,
    required this.baseUrl,
    required this.hasApiKey,
  });

  final AiProviderType provider;
  final String model;
  final String baseUrl;
  final bool hasApiKey;
}

class AiService {
  AiService({
    required SharedPreferences prefs,
    FlutterSecureStorage? secureStorage,
  })  : _prefs = prefs,
        _secure = secureStorage ?? const FlutterSecureStorage();

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  static const _keyApiKey = 'mithpoint_ai_api_key';
  static const _keyProvider = 'mithpoint_ai_provider';
  static const _keyModel = 'mithpoint_ai_model';
  static const _keyBaseUrl = 'mithpoint_ai_base_url';

  Future<AiConfig> loadConfig() async {
    final pCode = _prefs.getString(_keyProvider) ?? 'gemini';
    final provider = AiProviderType.values.firstWhere(
      (p) => p.code == pCode,
      orElse: () => AiProviderType.gemini,
    );
    final model = _prefs.getString(_keyModel) ?? provider.defaultModel;
    final baseUrl = _prefs.getString(_keyBaseUrl) ?? '';
    final key = await _secure.read(key: _keyApiKey);
    return AiConfig(
      provider: provider,
      model: model.isEmpty ? provider.defaultModel : model,
      baseUrl: baseUrl,
      hasApiKey: key != null && key.trim().isNotEmpty,
    );
  }

  Future<void> saveConfig({
    required AiProviderType provider,
    String? apiKey,
    String? model,
    String? baseUrl,
  }) async {
    await _prefs.setString(_keyProvider, provider.code);
    if (model != null && model.trim().isNotEmpty) {
      await _prefs.setString(_keyModel, model.trim());
    } else {
      await _prefs.setString(_keyModel, provider.defaultModel);
    }
    if (baseUrl != null) {
      await _prefs.setString(_keyBaseUrl, baseUrl.trim());
    }
    if (apiKey != null && apiKey.trim().isNotEmpty) {
      await _secure.write(key: _keyApiKey, value: apiKey.trim());
    }
  }

  Future<void> clearApiKey() async {
    await _secure.delete(key: _keyApiKey);
  }

  Future<String> generateText({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final config = await loadConfig();
    final apiKey = (await _secure.read(key: _keyApiKey))?.trim() ?? '';
    if (apiKey.isEmpty) {
      throw StateError(
          'No AI API key configured. Add your API key in Settings → Mitty (AI Assistant).');
    }

    switch (config.provider) {
      case AiProviderType.gemini:
        return _callGemini(apiKey, config.model, systemPrompt, userPrompt);
      case AiProviderType.openai:
        return _callOpenAi(
          apiKey,
          config.model,
          config.baseUrl.isEmpty
              ? 'https://api.openai.com/v1/chat/completions'
              : config.baseUrl,
          systemPrompt,
          userPrompt,
        );
      case AiProviderType.anthropic:
        return _callAnthropic(apiKey, config.model, systemPrompt, userPrompt);
    }
  }

  Future<String> testConnection() async {
    return generateText(
      systemPrompt: 'Reply in one short sentence confirming the connection works.',
      userPrompt: 'Ping from MithPoint.',
    );
  }

  Future<String> _callGemini(
    String apiKey,
    String model,
    String systemPrompt,
    String userPrompt,
  ) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'systemInstruction': {
              'parts': [
                {'text': systemPrompt}
              ],
            },
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': userPrompt}
                ],
              }
            ],
          }),
        )
        .timeout(const Duration(seconds: 25));

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      final msg = (body['error']?['message'] ?? res.body).toString();
      throw StateError('Gemini API error (${res.statusCode}): $msg');
    }
    final candidates = body['candidates'] as List?;
    final parts = candidates?.firstOrNull?['content']?['parts'] as List?;
    final text = parts?.map((p) => p['text'] ?? '').join('\n').trim() ?? '';
    if (text.isEmpty) throw StateError('Empty response from Gemini.');
    return text;
  }

  Future<String> _callOpenAi(
    String apiKey,
    String model,
    String endpoint,
    String systemPrompt,
    String userPrompt,
  ) async {
    final res = await http
        .post(
          Uri.parse(endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': model,
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': userPrompt},
            ],
          }),
        )
        .timeout(const Duration(seconds: 25));

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      final msg = (body['error']?['message'] ?? res.body).toString();
      throw StateError('OpenAI API error (${res.statusCode}): $msg');
    }
    final choices = body['choices'] as List?;
    final text =
        choices?.firstOrNull?['message']?['content']?.toString().trim() ?? '';
    if (text.isEmpty) throw StateError('Empty response from OpenAI.');
    return text;
  }

  Future<String> _callAnthropic(
    String apiKey,
    String model,
    String systemPrompt,
    String userPrompt,
  ) async {
    final res = await http
        .post(
          Uri.parse('https://api.anthropic.com/v1/messages'),
          headers: {
            'Content-Type': 'application/json',
            'x-api-key': apiKey,
            'anthropic-version': '2023-06-01',
          },
          body: jsonEncode({
            'model': model,
            'max_tokens': 1024,
            'system': systemPrompt,
            'messages': [
              {'role': 'user', 'content': userPrompt},
            ],
          }),
        )
        .timeout(const Duration(seconds: 25));

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      final msg = (body['error']?['message'] ?? res.body).toString();
      throw StateError('Anthropic API error (${res.statusCode}): $msg');
    }
    final content = body['content'] as List?;
    final text = content?.firstOrNull?['text']?.toString().trim() ?? '';
    if (text.isEmpty) throw StateError('Empty response from Anthropic.');
    return text;
  }
}
