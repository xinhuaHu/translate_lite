import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/app/selection_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('ftl/selection');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('拿到选中文字并去掉首尾空白', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'copySelection');
      return '  今天天气不错  ';
    });
    expect(await const SelectionCapture().capture(), '今天天气不错');
  });

  test('原生返回 null（没权限或没选中）时给空串', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await const SelectionCapture().capture(), isEmpty);
  });

  test('平台异常不抛出，退化为空串', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'copy_failed', message: '辅助功能未授权');
    });
    expect(await const SelectionCapture().capture(), isEmpty);
  });

  test('通道不存在（非 macOS）也不抛异常', () async {
    messenger.setMockMethodCallHandler(channel, null);
    expect(await const SelectionCapture().capture(), isEmpty);
  });
}
