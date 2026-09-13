import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/language_detector.dart';
import 'package:translate_lite/translate/languages.dart';

void main() {
  group('detectLanguage', () {
    test('纯中文识别为 zh', () {
      final guess = detectLanguage('今天天气不错，出去走走');
      expect(guess.code, 'zh');
      expect(guess.confidence, 1.0);
      expect(guess.isConfident, isTrue);
    });

    test('纯英文识别为 en', () {
      expect(detectLanguage('the quick brown fox').code, 'en');
    });

    test('带假名的日文识别为 ja', () {
      expect(detectLanguage('これはテストです').code, 'ja');
    });

    test('韩文识别为 ko', () {
      expect(detectLanguage('안녕하세요').code, 'ko');
    });

    test('西里尔字母识别为 ru', () {
      expect(detectLanguage('привет мир').code, 'ru');
    });

    test('没有字母类字符时返回 und 且不可信', () {
      final guess = detectLanguage('12345 ！！！');
      expect(guess.code, 'und');
      expect(guess.isConfident, isFalse);
    });

    test('中英混排按多数决', () {
      expect(detectLanguage('hello world 你好').code, 'en');
      expect(detectLanguage('你好世界朋友 hello').code, 'zh');
    });

    test('baseLanguage 去掉地区码', () {
      expect(baseLanguage('zh-CN'), 'zh');
      expect(baseLanguage('EN'), 'en');
      expect(baseLanguage('ja'), 'ja');
    });
  });

  group('LanguageRouter', () {
    const router = LanguageRouter(target: 'zh-CN');

    test('中文 + 目标中文 -> 换向到英语', () {
      final decision = router.resolve('今天天气不错');
      expect(decision.to, 'en');
      expect(decision.switched, isTrue);
      expect(decision.from, 'zh');
    });

    test('英文 + 目标中文 -> 正常译成中文', () {
      final decision = router.resolve('good morning');
      expect(decision.to, 'zh-CN');
      expect(decision.switched, isFalse);
    });

    test('目标英语时，英文文本换向到中文', () {
      const enRouter = LanguageRouter(target: 'en');
      final decision = enRouter.resolve('good morning');
      expect(decision.to, 'zh-CN');
      expect(decision.switched, isTrue);
    });

    test('关闭自动换向就始终用目标语言', () {
      const off = LanguageRouter(target: 'zh-CN', autoSwitch: false);
      final decision = off.resolve('今天天气不错');
      expect(decision.to, 'zh-CN');
      expect(decision.switched, isFalse);
    });

    test('判断不出来时 from 交给服务端 auto', () {
      final decision = router.resolve('12345');
      expect(decision.from, 'auto');
      expect(decision.to, 'zh-CN');
    });

    test('显式指定源语言时以用户选择为准', () {
      final decision = router.resolve('你好世界', sourceLanguage: 'en');
      expect(decision.from, 'en');
      expect(decision.to, 'zh-CN', reason: '源是英语、目标是中文，不需要换向');
      expect(decision.switched, isFalse);
    });

    test('显式源语言撞上目标语言同样换向', () {
      final decision = router.resolve('hello world', sourceLanguage: 'zh-CN');
      expect(decision.from, 'zh-CN');
      expect(decision.to, 'en');
      expect(decision.switched, isTrue);
    });

    test('备用语言可配置', () {
      const custom = LanguageRouter(target: 'zh-CN', alternate: 'ja');
      expect(custom.resolve('你好').to, 'ja');
    });
  });

  group('语言表', () {
    test('label 查得到，未知 code 原样返回', () {
      expect(languageLabel('zh-CN'), '简体中文');
      expect(languageLabel('en'), '英语');
      expect(languageLabel('xx-YY'), 'xx-YY');
    });

    test('地区码、下划线、大小写都能转成中文名', () {
      expect(languageLabel('zh-CN'), '简体中文');
      expect(languageLabel('zh_CN'), '简体中文');
      expect(languageLabel('zh'), '中文');
      expect(languageLabel('EN'), '英语');
      expect(languageLabel('en-US'), '英语');
      expect(languageLabel('und'), '未知');
    });

    test('自动检测与自动选择是两个不同的特殊项', () {
      expect(kAutoDetect.code, 'auto');
      expect(kAutoTarget.code, 'auto');
      expect(kAutoDetect.label, '自动检测');
      expect(kAutoTarget.label, '自动选择');
    });
  });
}
