import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/app/app_host.dart';
import 'package:translate_lite/app/host_config.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ftl_chain_');
    file = File('${dir.path}/config.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('AI 关着时只用选中的引擎（默认 Google）', () {
    final host = AppHost(
      config: HostConfig(file: file, providerId: 'google'),
    );
    expect(host.aiEnabled, isFalse);
    expect(host.providerChain, <String>['google']);
  });

  test('AI 打开时 AI 优先，失败再回退到选中引擎', () {
    final host = AppHost(
      config: HostConfig(file: file, providerId: 'google', aiEnabled: true),
    );
    expect(host.providerChain, <String>['ai', 'google']);
  });

  test('选中插件时也能和 AI 组合', () {
    // selectedProviderId 由 start() 从配置读入，这里直接模拟"用户选中了插件"
    final host = AppHost(config: HostConfig(file: file, aiEnabled: true))
      ..selectedProviderId = 'example-echo';
    expect(host.providerChain, <String>['ai', 'example-echo']);
  });

  test('旧配置里的 provider=auto 会被归一到 google', () async {
    file.writeAsStringSync('{"provider": "auto"}');
    final host = AppHost(config: HostConfig.load(file));
    await host.start();
    expect(host.selectedProviderId, 'google');
  }, skip: '需要原生插件，留给真机验证');
}
