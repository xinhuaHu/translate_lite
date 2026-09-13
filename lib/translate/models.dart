/// 翻译场景。OCR 场景下插件可自行纠错。
enum TranslateScene { manual, selection, ocr }

/// 翻译请求。provider 只接收文本与语言，不接触系统能力。
class TranslateRequest {
  const TranslateRequest({
    required this.text,
    this.from = 'auto',
    this.to = 'zh-CN',
    this.scene = TranslateScene.manual,
    this.model,
    this.prompt,
  });

  final String text;
  final String from;
  final String to;
  final TranslateScene scene;

  /// AI provider 使用的模型名，参与缓存键。
  final String? model;

  /// 固定短模板 prompt，不做动态长拼接。
  final String? prompt;

  TranslateRequest replaceText(String value) => TranslateRequest(
        text: value,
        from: from,
        to: to,
        scene: scene,
        model: model,
        prompt: prompt,
      );

  /// 缓存键后缀 = 文本 + 语言 + 模型 + prompt（由调用方拼上 providerId）。
  String get cacheKey => '$from|$to|${scene.name}|${model ?? ''}|${prompt ?? ''}|$text';
}

class TranslateResult {
  const TranslateResult({
    required this.text,
    required this.providerId,
    this.detectedSource,
    this.fromCache = false,
    this.chunkCount = 1,
  });

  final String text;
  final String providerId;
  final String? detectedSource;
  final bool fromCache;
  final int chunkCount;
}

/// provider 配置：扁平字符串表，便于从配置存储或插件 manifest 注入。
class ProviderConfig {
  const ProviderConfig([this.values = const {}]);

  final Map<String, String> values;

  String? operator [](String key) => values[key];

  bool get isEmpty => values.isEmpty;
}

/// provider 配置字段声明。宿主设置面板据此渲染表单，插件 manifest 也复用这个模型。
class ConfigField {
  const ConfigField({
    required this.key,
    required this.label,
    this.secret = false,
    this.hint,
    this.defaultValue,
  });

  final String key;
  final String label;

  /// 敏感字段（apiKey 之类），界面上做遮蔽。
  final bool secret;
  final String? hint;
  final String? defaultValue;

  factory ConfigField.fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    if (key is! String || key.isEmpty) {
      throw TranslateException('config 字段缺少 key', code: 'bad_manifest');
    }
    return ConfigField(
      key: key,
      label: (json['label'] as String?) ?? key,
      secret: json['secret'] == true,
      hint: json['hint'] as String?,
      defaultValue: json['default'] as String?,
    );
  }
}

class TranslateException implements Exception {
  TranslateException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() =>
      code == null ? 'TranslateException: $message' : 'TranslateException[$code]: $message';
}
