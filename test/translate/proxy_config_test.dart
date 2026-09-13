import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/proxy_config.dart';

void main() {
  test('解析 http 代理地址', () {
    final proxy = ProxyConfig.parse('http://127.0.0.1:7890');
    expect(proxy?.host, '127.0.0.1');
    expect(proxy?.port, 7890);
    expect(proxy?.url, 'http://127.0.0.1:7890');
  });

  test('没有 scheme 也能解析', () {
    expect(ProxyConfig.parse('127.0.0.1:7890')?.port, 7890);
  });

  test('socks5 被忽略，因为 dart:io 不支持', () {
    expect(ProxyConfig.parse('socks5://127.0.0.1:7890'), isNull);
  });

  test('空值不算代理', () {
    expect(ProxyConfig.parse(''), isNull);
    expect(ProxyConfig.parse('   '), isNull);
  });

  test('从环境变量按优先级识别', () {
    final proxy = ProxyConfig.detect(<String, String>{
      'all_proxy': 'socks5://127.0.0.1:7890',
      'https_proxy': 'http://127.0.0.1:7890',
    });
    expect(proxy?.port, 7890);
    expect(ProxyConfig.detect(<String, String>{'no_proxy': 'x'}), isNull);
  });

  test('本机地址直连，其余走代理', () {
    const proxy = ProxyConfig(host: '127.0.0.1', port: 7890);
    expect(proxy.directiveFor(Uri.parse('http://localhost:8080/x')), 'DIRECT');
    expect(
      proxy.directiveFor(Uri.parse('https://translate.googleapis.com/x')),
      'PROXY 127.0.0.1:7890',
    );
  });
}
