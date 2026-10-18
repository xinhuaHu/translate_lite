import '../host_fetch.dart';
import '../models.dart';
import '../translate_provider.dart';

/// Google 免费端点（translate_a/single），无需 apiKey。
class GoogleTranslateProvider extends TranslateProvider {
  GoogleTranslateProvider({required this.fetch});

  final HostFetch fetch;

  static const String host = 'translate.googleapis.com';

  @override
  String get id => 'google';

  @override
  String get displayName => 'Google 翻译';

  @override
  bool get requiresApiKey => false;

  @override
  Future<TranslateResult> translate(TranslateRequest request) async {
    final uri = Uri.https(host, '/translate_a/single', <String, String>{
      'client': 'gtx',
      'sl': request.from,
      'tl': request.to,
      'dt': 't',
      'q': request.text,
    });

    final response = await fetch.send(url: uri);
    if (!response.isOk) {
      throw TranslateException(
        'Google 返回 ${response.statusCode}',
        code: 'http_${response.statusCode}',
      );
    }

    final data = response.decodeJsonList();
    if (data.isEmpty || data.first is! List) {
      throw TranslateException('Google 响应结构异常', code: 'bad_payload');
    }

    final buffer = StringBuffer();
    for (final segment in data.first as List<dynamic>) {
      if (segment is List && segment.isNotEmpty && segment.first is String) {
        buffer.write(segment.first as String);
      }
    }

    final detected = (data.length > 2 && data[2] is String)
        ? data[2] as String
        : null;
    return TranslateResult(
      text: buffer.toString(),
      providerId: id,
      detectedSource: detected,
    );
  }
}
