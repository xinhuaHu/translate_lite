import 'dart:convert';

import '../ai_presets.dart';
import '../host_fetch.dart';
import '../models.dart';
import '../translate_provider.dart';

/// OpenAI 兼容的 AI 翻译。
///
/// 设计取舍（参考了几个开源翻译工具的常见做法）：
/// - 只要端点兼容 `/chat/completions` 就支持，换 baseUrl + model 即可
/// - 固定短系统提示，不拼长说明；用户可覆盖
/// - temperature 默认压到 0.2，翻译不需要发散
/// - 推理模型（o1/o3/gpt-5 之类）不吃 temperature / system，改用 max_completion_tokens
/// - 429 / 5xx / 超时重试一次，指数退避
class AiTranslateProvider extends TranslateProvider {
  AiTranslateProvider({required this.fetch});

  final HostFetch fetch;

  static const String defaultModel = 'gpt-4o-mini';
  static const String defaultBaseUrl =
      'https://api.openai.com/v1/chat/completions';
  static const int defaultMaxTokens = 800;
  static const int maxTokensCap = 1500;
  static const double defaultTemperature = 0.2;

  String? _apiKey;
  String _baseUrl = defaultBaseUrl;
  String _model = defaultModel;
  String? _systemPrompt;
  String? _userTemplate;
  double _temperature = defaultTemperature;
  int _maxTokens = defaultMaxTokens;

  @override
  String get id => 'ai';

  @override
  String get displayName => 'AI 翻译';

  /// 本地端点（Ollama / LM Studio）不需要 key，所以这里按 baseUrl 判断。
  @override
  bool get requiresApiKey {
    final url = _baseUrl.toLowerCase();
    if (url.contains('127.0.0.1') || url.contains('localhost')) return false;
    return true;
  }

  @override
  List<ConfigField> get configFields => const <ConfigField>[
    ConfigField(key: 'apiKey', label: 'API Key', secret: true),
    ConfigField(
      key: 'baseUrl',
      label: '接口地址（OpenAI 兼容）',
      hint: 'https://api.deepseek.com/v1/chat/completions',
      defaultValue: defaultBaseUrl,
    ),
    ConfigField(
      key: 'model',
      label: '模型',
      hint: 'gpt-4o-mini',
      defaultValue: defaultModel,
    ),
    ConfigField(
      key: 'temperature',
      label: 'temperature',
      hint: '0 最稳定，默认 0.2',
      defaultValue: '0.2',
    ),
    ConfigField(
      key: 'maxTokens',
      label: 'max_tokens',
      hint: '默认 800，上限 1500',
      defaultValue: '800',
    ),
    ConfigField(
      key: 'systemPrompt',
      label: '自定义系统提示（留空用内置）',
      hint: '内置已包含：只输出译文、保留格式、OCR 纠错',
    ),
    ConfigField(
      key: 'userTemplate',
      label: '自定义用户模板（可用 {text} {to}）',
      hint: '{text}',
    ),
  ];

  @override
  Future<void> init(ProviderConfig config) async {
    _apiKey = _clean(config['apiKey']);
    _baseUrl = _clean(config['baseUrl']) ?? defaultBaseUrl;
    _model = _clean(config['model']) ?? defaultModel;
    _systemPrompt = _clean(config['systemPrompt']);
    _userTemplate = _clean(config['userTemplate']);
    _temperature = _clampTemperature(
      double.tryParse(config['temperature'] ?? ''),
    );
    final rawTokens = int.tryParse(config['maxTokens'] ?? '');
    _maxTokens = (rawTokens ?? defaultMaxTokens).clamp(1, maxTokensCap);
  }

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static double _clampTemperature(double? value) {
    if (value == null || value.isNaN) return defaultTemperature;
    if (value < 0) return 0;
    if (value > 1) return 1;
    return value;
  }

  static bool _looksLikeReasoningModel(String model) {
    final lower = model.toLowerCase();
    return lower.startsWith('o1') ||
        lower.startsWith('o3') ||
        lower.startsWith('o4') ||
        lower.startsWith('gpt-5') ||
        lower.contains('reasoner');
  }

  Uri get _endpoint {
    final raw = _baseUrl.trim();
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme) {
      throw TranslateException('接口地址不合法：$raw', code: 'bad_endpoint');
    }
    return uri;
  }

  /// 系统提示：固定短模板，只按场景补一句。
  String _buildSystemPrompt(String to, TranslateScene scene) {
    final custom = _systemPrompt;
    if (custom != null) return custom;
    final ocrRule = scene == TranslateScene.ocr
        ? ' The text comes from OCR: silently repair obvious recognition errors '
              '(broken words, missing spaces, wrong punctuation) while translating.'
        : '';
    return 'You are a translation engine. Translate the user text into $to. '
        'Output only the translation: no explanations, no quotes, no labels, '
        'no romanization. Keep line breaks, markdown, code, URLs and numbers '
        'unchanged.$ocrRule';
  }

  String _buildUserContent(TranslateRequest request) {
    final template = _userTemplate;
    if (template == null) return request.text;
    return template
        .replaceAll('{text}', request.text)
        .replaceAll('{to}', request.to)
        .replaceAll('{from}', request.from);
  }

  Map<String, Object> buildBody(TranslateRequest request) {
    final reasoning = _looksLikeReasoningModel(_model);
    final body = <String, Object>{
      'model': request.model ?? _model,
      'messages': <Map<String, String>>[
        if (!reasoning)
          <String, String>{
            'role': 'system',
            'content': _buildSystemPrompt(request.to, request.scene),
          },
        <String, String>{'role': 'user', 'content': _buildUserContent(request)},
      ],
    };
    if (reasoning) {
      // 推理模型不认 max_tokens / temperature，用新字段
      body['max_completion_tokens'] = _maxTokens;
    } else {
      body['max_tokens'] = _maxTokens;
      body['temperature'] = _temperature;
    }
    return body;
  }

  @override
  Future<TranslateResult> translate(TranslateRequest request) async {
    if (request.text.trim().isEmpty) {
      return TranslateResult(text: '', providerId: id);
    }
    final apiKey = _apiKey;
    if (requiresApiKey && (apiKey == null || apiKey.isEmpty)) {
      throw TranslateException('AI 翻译需要 apiKey', code: 'missing_api_key');
    }

    final uri = _endpoint;
    final body = buildBody(request);
    final headers = <String, String>{
      if (apiKey != null && apiKey.isNotEmpty)
        'authorization': 'Bearer $apiKey',
    };

    FetchResponse response = await fetch.postJson(uri, body, headers: headers);
    if (response.statusCode == 429 || response.statusCode >= 500) {
      // 限流/服务端抖动：等一会儿再试一次，别把脏结果丢给用户
      await Future<void>.delayed(const Duration(milliseconds: 800));
      response = await fetch.postJson(uri, body, headers: headers);
    }
    if (!response.isOk) {
      throw TranslateException(
        'AI 返回 ${response.statusCode}: ${_errorMessage(response.body)}',
        code: 'http_${response.statusCode}',
      );
    }

    final data = response.decodeJsonMap();
    final text = _extractText(data);
    if (text == null || text.isEmpty) {
      throw TranslateException('AI 没有返回可用译文', code: 'bad_payload');
    }
    return TranslateResult(text: text, providerId: id);
  }

  static String _errorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map && error['message'] is String) {
          return error['message'] as String;
        }
        if (error is String) return error;
      }
    } on FormatException {
      // 不是 JSON，退回原文
    }
    return body.length > 200 ? '${body.substring(0, 200)}…' : body;
  }

  static String? _extractText(Map<String, dynamic> data) {
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) return null;
    final first = choices.first;
    if (first is! Map) return null;
    final message = first['message'];
    if (message is! Map) return null;
    final content = message['content'];
    if (content is String) return _cleanOutput(content);
    // 少数网关把内容塞在数组里
    if (content is List) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is Map && part['text'] is String) {
          buffer.write(part['text'] as String);
        }
      }
      return _cleanOutput(buffer.toString());
    }
    return null;
  }

  /// 去掉模型爱加的外壳：代码围栏、"译文："前缀、整体引号。
  static String _cleanOutput(String raw) {
    var text = raw.trim();
    final fence = RegExp(r'^```[a-zA-Z]*\n([\s\S]*?)\n```$');
    final fenced = fence.firstMatch(text);
    if (fenced != null) text = fenced.group(1)!.trim();

    final label = RegExp(
      r'^(译文|翻译|Translation|Translated)\s*[:：]\s*',
      caseSensitive: false,
    );
    text = text.replaceFirst(label, '').trim();

    if (text.length >= 2 &&
        ((text.startsWith('"') && text.endsWith('"')) ||
            (text.startsWith('“') && text.endsWith('”')))) {
      text = text.substring(1, text.length - 1).trim();
    }
    return text;
  }

  /// 估算 token 数，用于分块前的预判（4 字符 ≈ 1 token）。
  static int estimateTokens(String text) =>
      (utf8.encode(text).length / 4).ceil();

  /// 供设置页回显：当前 baseUrl 对应哪个预设。
  AiPreset? get currentPreset => presetForBaseUrl(_baseUrl);
}
