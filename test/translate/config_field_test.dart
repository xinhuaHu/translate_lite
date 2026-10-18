import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/providers/ai_translate_provider.dart';
import 'package:translate_lite/translate/providers/bing_translate_provider.dart';
import 'package:translate_lite/translate/providers/google_translate_provider.dart';
import 'package:translate_lite/translate/host_fetch.dart';

void main() {
  test('ConfigField.fromJson 缺 key 时报错', () {
    expect(
      () => ConfigField.fromJson(<String, dynamic>{'label': 'x'}),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'bad_manifest'),
      ),
    );
  });

  test('ConfigField.fromJson 读出默认值与敏感标记', () {
    final field = ConfigField.fromJson(<String, dynamic>{
      'key': 'apiKey',
      'secret': true,
      'default': 'x',
    });
    expect(field.label, 'apiKey');
    expect(field.secret, isTrue);
    expect(field.defaultValue, 'x');
  });

  test('需要 key 的 provider 都声明了 apiKey 字段', () {
    final fetch = HostFetch();
    for (final provider in <Object>[
      BingTranslateProvider(fetch: fetch),
      AiTranslateProvider(fetch: fetch),
    ]) {
      final fields = (provider as dynamic).configFields as List<ConfigField>;
      expect(fields.map((f) => f.key), contains('apiKey'));
      expect(fields.firstWhere((f) => f.key == 'apiKey').secret, isTrue);
    }
  });

  test('Google 免密钥，不需要任何字段', () {
    final provider = GoogleTranslateProvider(fetch: HostFetch());
    expect(provider.requiresApiKey, isFalse);
    expect(provider.configFields, isEmpty);
  });
}
