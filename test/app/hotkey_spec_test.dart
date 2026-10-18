import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/app/hotkey_spec.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

void main() {
  test('解析带修饰键的组合', () {
    final spec = HotkeySpec.parse('meta+shift+T');
    expect(spec, isNotNull);
    expect(spec!.keyLabel, 'T');
    expect(spec.modifiers, <HotKeyModifier>[
      HotKeyModifier.meta,
      HotKeyModifier.shift,
    ]);
    expect(spec.label, 'meta+shift+T');
  });

  test('修饰键别名都认，大小写不敏感', () {
    expect(HotkeySpec.parse('command+option+p')!.label, 'meta+alt+P');
    expect(HotkeySpec.parse('CMD+CTRL+D')!.label, 'meta+ctrl+D');
    expect(HotkeySpec.parse('Control+Alt+Delete')!.keyLabel, 'Delete');
  });

  test('特殊键名可用', () {
    expect(HotkeySpec.parse('alt+Space')!.displayKeyLabel, 'Space');
    expect(HotkeySpec.parse('alt+Space')!.label, 'alt+Space');
    expect(HotkeySpec.parse('ctrl+F1')!.keyLabel, 'F1');
    expect(HotkeySpec.parse('meta+ArrowUp')!.keyLabel, 'Arrow Up');
  });

  test('非法输入返回 null 而不是抛异常', () {
    expect(HotkeySpec.parse(''), isNull);
    expect(HotkeySpec.parse('meta+shift'), isNull, reason: '只有修饰键没有主键');
    expect(HotkeySpec.parse('meta+这个键不存在'), isNull);
  });

  test('能生成可注册的 HotKey', () {
    final hotKey = HotkeySpec.parse('meta+shift+T')!.toHotKey();
    expect(hotKey, isNotNull);
    expect(hotKey!.identifier, 'translate-selection');
    expect(hotKey.scope, HotKeyScope.system);
    expect(hotKey.modifiers, contains(HotKeyModifier.shift));
  });

  test('从录制结果反推文本表示，可原样往返', () {
    final original = HotkeySpec.parse('meta+shift+T')!;
    final hotKey = original.toHotKey()!;
    final back = HotkeySpec.fromHotKey(hotKey);
    expect(back.label, original.label);
  });

  test('默认快捷键本身是合法的', () {
    expect(HotkeySpec.parse(HotkeySpec.defaultLabel), isNotNull);
    expect(HotkeySpec.parse(HotkeySpec.defaultOcrLabel), isNotNull);
  });

  test('两个默认快捷键不重复', () {
    expect(HotkeySpec.defaultOcrLabel, isNot(HotkeySpec.defaultLabel));
  });
}
