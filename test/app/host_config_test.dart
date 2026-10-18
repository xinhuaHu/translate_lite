import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/app/host_config.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('ftl_cfg_'));

  tearDown(() => dir.deleteSync(recursive: true));

  test('首次启动读到默认值', () {
    final config = HostConfig.load(File('${dir.path}/config.json'));
    expect(config.providerId, 'google');
    expect(config.targetLanguage, 'zh-CN');
  });

  test('保存后能读回，代理被解析', () {
    final file = File('${dir.path}/config.json');
    final config = HostConfig(
      file: file,
      proxyUrl: 'http://127.0.0.1:7890',
      providerId: 'bing',
    );
    config.save();

    final loaded = HostConfig.load(file);
    expect(loaded.providerId, 'bing');
    expect(loaded.proxy?.port, 7890);
    expect(jsonDecode(file.readAsStringSync()), isA<Map<String, dynamic>>());
  });

  test('配置损坏时回落默认值而不是抛异常', () {
    final file = File('${dir.path}/config.json')..writeAsStringSync('{ broken');
    final config = HostConfig.load(file);
    expect(config.providerId, 'google');
  });

  test('自动换向开关与备用语言能存取', () {
    final file = File('${dir.path}/config.json');
    HostConfig(
      file: file,
      autoSwitchLanguage: false,
      alternateLanguage: 'ja',
    ).save();

    final loaded = HostConfig.load(file);
    expect(loaded.autoSwitchLanguage, isFalse);
    expect(loaded.alternateLanguage, 'ja');
  });

  test('旧配置没有新字段时取默认值', () {
    final file = File('${dir.path}/config.json')
      ..writeAsStringSync('{"provider":"google","targetLanguage":"zh-CN"}');
    final loaded = HostConfig.load(file);
    expect(loaded.autoSwitchLanguage, isTrue);
    expect(loaded.alternateLanguage, 'en');
  });

  test('AI 开关默认关闭，能存取', () {
    final file = File('${dir.path}/config.json');
    expect(HostConfig.load(file).aiEnabled, isFalse, reason: 'AI 默认禁用');

    HostConfig(file: file, aiEnabled: true).save();
    expect(HostConfig.load(file).aiEnabled, isTrue);
  });

  test('源语言能存取，缺省是自动检测', () {
    final file = File('${dir.path}/config.json');
    expect(HostConfig.load(file).sourceLanguage, 'auto');

    HostConfig(
      file: file,
      sourceLanguage: 'en',
      targetLanguage: 'zh-CN',
    ).save();
    expect(HostConfig.load(file).sourceLanguage, 'en');
  });

  test('目标选自动选择时打开换向，选具体语言时写死目标', () {
    final config = HostConfig(file: File('${dir.path}/config.json'));
    config.setTargetMode('en');
    expect(config.autoSwitchLanguage, isFalse);
    expect(config.targetLanguage, 'en');

    config.setTargetMode('auto');
    expect(config.autoSwitchLanguage, isTrue);
    expect(config.targetLanguage, 'en', reason: '自动选择只改开关，不动上次的目标语言');
  });

  test('交换方向：自动检测 → 具体语言 会互换位置', () {
    final config = HostConfig(file: File('${dir.path}/config.json'))
      ..sourceLanguage = 'auto'
      ..setTargetMode('en');
    config.swapLanguages();
    expect(config.sourceLanguage, 'en');
    expect(config.autoSwitchLanguage, isTrue, reason: '源语言来自具体语言，目标回到自动选择');
  });

  test('交换方向：中文 → 英语 变成 英语 → 中文', () {
    final config = HostConfig(file: File('${dir.path}/config.json'))
      ..sourceLanguage = 'zh-CN'
      ..setTargetMode('en');
    config.swapLanguages();
    expect(config.sourceLanguage, 'en');
    expect(config.targetLanguage, 'zh-CN');
    expect(config.autoSwitchLanguage, isFalse);
  });

  test('截图快捷键能存取，缺省是 meta+shift+O', () {
    final file = File('${dir.path}/config.json');
    expect(HostConfig.load(file).ocrHotkey, 'meta+shift+O');

    HostConfig(file: file, ocrHotkey: 'ctrl+shift+9').save();
    expect(HostConfig.load(file).ocrHotkey, 'ctrl+shift+9');
  });

  test('两个快捷键互不干扰', () {
    final file = File('${dir.path}/config.json');
    HostConfig(
      file: file,
      hotkey: 'meta+shift+T',
      ocrHotkey: 'meta+shift+O',
    ).save();
    final loaded = HostConfig.load(file);
    expect(loaded.hotkey, 'meta+shift+T');
    expect(loaded.ocrHotkey, 'meta+shift+O');
  });

  test('providerConfig 能存取多组配置', () {
    final file = File('${dir.path}/config.json');
    HostConfig(file: file)
      ..providerConfigs['ai'] = <String, String>{
        'apiKey': 'sk-1',
        'model': 'gpt-4o-mini',
      }
      ..providerConfigs['bing'] = <String, String>{
        'apiKey': 'b-1',
        'region': 'eastasia',
      }
      ..save();

    final loaded = HostConfig.load(file);
    expect(loaded.providerConfigs['ai']?['apiKey'], 'sk-1');
    expect(loaded.providerConfigs['bing']?['region'], 'eastasia');
  });
}
