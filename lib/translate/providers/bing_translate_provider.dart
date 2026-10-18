import '../host_fetch.dart';
import '../models.dart';
import '../translate_provider.dart';

/// Azure / Bing Translator v3，需要 apiKey 与 region。
class BingTranslateProvider extends TranslateProvider {
  BingTranslateProvider({required this.fetch});

  final HostFetch fetch;

  static const String host = 'api.cognitive.microsofttranslator.com';

  String? _apiKey;
  String _region = 'global';

  @override
  String get id => 'bing';

  @override
  String get displayName => 'Bing 翻译';

  @override
  bool get requiresApiKey => true;

  @override
  List<ConfigField> get configFields => const <ConfigField>[
    ConfigField(
      key: 'apiKey',
      label: 'API Key',
      secret: true,
      hint: 'Azure 订阅密钥',
    ),
    ConfigField(
      key: 'region',
      label: 'Region',
      hint: '例如 eastasia',
      defaultValue: 'global',
    ),
  ];

  @override
  Future<void> init(ProviderConfig config) async {
    _apiKey = config['apiKey'];
    final region = config['region'];
    if (region != null && region.isNotEmpty) _region = region;
  }

  @override
  Future<TranslateResult> translate(TranslateRequest request) async {
    final apiKey = _apiKey;
    if (apiKey == null || apiKey.isEmpty) {
      throw TranslateException('Bing 需要 apiKey', code: 'missing_api_key');
    }

    final params = <String, String>{'api-version': '3.0', 'to': request.to};
    if (request.from != 'auto') params['from'] = request.from;

    final uri = Uri.https(host, '/translate', params);
    final response = await fetch.postJson(
      uri,
      <Map<String, String>>[
        <String, String>{'Text': request.text},
      ],
      headers: <String, String>{
        'Ocp-Apim-Subscription-Key': apiKey,
        'Ocp-Apim-Subscription-Region': _region,
      },
    );

    if (!response.isOk) {
      throw TranslateException(
        'Bing 返回 ${response.statusCode}',
        code: 'http_${response.statusCode}',
      );
    }

    final data = response.decodeJsonList();
    if (data.isEmpty || data.first is! Map) {
      throw TranslateException('Bing 响应结构异常', code: 'bad_payload');
    }

    final first = data.first as Map<String, dynamic>;
    final translations = first['translations'];
    if (translations is! List || translations.isEmpty) {
      throw TranslateException('Bing 未返回译文', code: 'bad_payload');
    }

    final top = translations.first as Map<String, dynamic>;
    return TranslateResult(
      text: (top['text'] as String?) ?? '',
      providerId: id,
      detectedSource:
          (first['detectedLanguage'] as Map<String, dynamic>?)?['language']
              as String?,
    );
  }
}
