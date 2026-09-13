import 'dart:convert';

import '../host_fetch.dart';
import '../models.dart';
import '../translate_provider.dart';

/// OpenAI 兼容的 AI 翻译。默认小模型，max_tokens 默认 800，上限 1500。
class AiTranslateProvider extends TranslateProvider {
  AiTranslateProvider({required this.fetch});

  final HostFetch fetch;

  static const int defaultMaxTokens = 800;
  static const int maxTokensCap = 1500;
  static const String defaultModel = 'gpt-4o-mini';

  String? _apiKey;
  String _model = defaultModel;
  String _host = 'api.openai.com';
  int _maxTokens = defaultMaxTokens;
  String? _systemPrompt;

  @override
  String get id => 'ai';

  @override
  String get displayName => 'AI 翻译';

  @override
  bool get requiresApiKey => true;

  @override
  List<ConfigField> get configFields => const <ConfigField>[
    ConfigField(key: 'apiKey', label: 'API Key', secret: true),
    ConfigField(key: 'model', label: '模型', defaultValue: defaultModel),
    ConfigField(key: 'host', label: '接口域名', hint: 'OpenAI 兼容', defaultValue: 'api.openai.com'),
    ConfigField(key: 'maxTokens', label: 'max_tokens', hint: '默认 800，上限 1500', defaultValue: '800'),
  ];

  @override
  Future<void> init(ProviderConfig config) async {
    _apiKey = config['apiKey'];
    _model = config['model'] ?? defaultModel;
    _host = config['host'] ?? _host;
    _systemPrompt = config['systemPrompt'];
    final raw = int.tryParse(config['maxTokens'] ?? '');
    _maxTokens = (raw ?? defaultMaxTokens).clamp(1, maxTokensCap);
  }

  @override
  Future<TranslateResult> translate(TranslateRequest request) async {
    final apiKey = _apiKey;
    if (apiKey == null || apiKey.isEmpty) {
      throw TranslateException('AI 翻译需要 apiKey', code: 'missing_api_key');
    }

    final uri = Uri.https(_host, '/v1/chat/completions');
    final response = await fetch.postJson(
      uri,
      <String, Object>{
        'model': request.model ?? _model,
        'max_tokens': _maxTokens,
        // 固定短模板，不带历史对话
        'messages': <Map<String, String>>[
          <String, String>{
            'role': 'system',
            'content': _systemPrompt ?? 'Translate into ${request.to}. Output only the translation.',
          },
          <String, String>{'role': 'user', 'content': request.text},
        ],
      },
      headers: <String, String>{'authorization': 'Bearer $apiKey'},
    );

    if (!response.isOk) {
      throw TranslateException('AI 返回 ${response.statusCode}', code: 'http_${response.statusCode}');
    }

    final data = response.decodeJsonMap();
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) {
      throw TranslateException('AI 未返回结果', code: 'bad_payload');
    }
    final message = (choices.first as Map<String, dynamic>)['message'];
    final content = message is Map<String, dynamic> ? message['content'] as String? : null;
    if (content == null) {
      throw TranslateException('AI 响应缺少 content', code: 'bad_payload');
    }

    return TranslateResult(text: content.trim(), providerId: id);
  }

  /// 估算 token 数，用于分块前的预判（4 字符 ≈ 1 token）。
  static int estimateTokens(String text) => (utf8.encode(text).length / 4).ceil();
}
