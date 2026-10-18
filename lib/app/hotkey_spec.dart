import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

/// 快捷键的文本表示，形如 `meta+shift+T`。
///
/// 修饰键认这些写法：meta/cmd/command、ctrl/control、alt/option、shift。
/// 主键用逻辑键名（T、F1、Space、Escape、ArrowUp...），大小写不敏感。
class HotkeySpec {
  const HotkeySpec({required this.keyLabel, required this.modifiers});

  static const String defaultLabel = 'meta+shift+T';

  /// 截图翻译的默认快捷键。
  static const String defaultOcrLabel = 'meta+shift+O';

  /// 主键的逻辑键名，例如 `T`。
  final String keyLabel;
  final List<HotKeyModifier> modifiers;

  static const Map<String, HotKeyModifier> _modifierAliases =
      <String, HotKeyModifier>{
        'meta': HotKeyModifier.meta,
        'cmd': HotKeyModifier.meta,
        'command': HotKeyModifier.meta,
        'super': HotKeyModifier.meta,
        'ctrl': HotKeyModifier.control,
        'control': HotKeyModifier.control,
        'alt': HotKeyModifier.alt,
        'option': HotKeyModifier.alt,
        'opt': HotKeyModifier.alt,
        'shift': HotKeyModifier.shift,
      };

  static String modifierLabel(HotKeyModifier modifier) => switch (modifier) {
    HotKeyModifier.meta => 'meta',
    HotKeyModifier.control => 'ctrl',
    HotKeyModifier.alt => 'alt',
    HotKeyModifier.shift => 'shift',
    _ => modifier.name,
  };

  /// 逻辑键名 -> 键。惰性建表，一次约一千条。
  /// 比较时忽略大小写和空格，这样 `ArrowUp` 和 `Arrow Up` 都能认。
  /// 注意：空格键的 keyLabel 就是一个空格，归一化后为空串，得单独补别名。
  static final Map<String, LogicalKeyboardKey> _keysByLabel =
      <String, LogicalKeyboardKey>{
        for (final key in LogicalKeyboardKey.knownLogicalKeys)
          if (_normalize(key.keyLabel).isNotEmpty)
            _normalize(key.keyLabel): key,
        'space': LogicalKeyboardKey.space,
        'spacebar': LogicalKeyboardKey.space,
      };

  static String _normalize(String label) =>
      label.toLowerCase().replaceAll(' ', '');

  static LogicalKeyboardKey? findKey(String label) =>
      _keysByLabel[_normalize(label)];

  static HotkeySpec? parse(String raw) {
    final tokens = raw
        .split('+')
        .map((token) => token.trim())
        .where((token) => token.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) return null;

    final modifiers = <HotKeyModifier>[];
    String? keyLabel;
    for (final token in tokens) {
      final modifier = _modifierAliases[token.toLowerCase()];
      if (modifier != null) {
        if (!modifiers.contains(modifier)) modifiers.add(modifier);
        continue;
      }
      keyLabel = token;
    }
    if (keyLabel == null) return null;
    final key = findKey(keyLabel);
    if (key == null) return null;
    return HotkeySpec(keyLabel: key.keyLabel, modifiers: modifiers);
  }

  /// 从录制结果反推文本表示。
  static HotkeySpec fromHotKey(HotKey hotKey) {
    final label = hotKey.logicalKey.keyLabel;
    return HotkeySpec(
      keyLabel: label.isEmpty ? '?' : label,
      modifiers: hotKey.modifiers ?? const <HotKeyModifier>[],
    );
  }

  /// 展示用的主键名。空格键的原始 label 是空白字符，显示成 Space。
  String get displayKeyLabel =>
      _normalize(keyLabel).isEmpty ? 'Space' : keyLabel;

  String get label =>
      <String>[...modifiers.map(modifierLabel), displayKeyLabel].join('+');

  HotKey? toHotKey({String identifier = 'translate-selection'}) {
    final key = findKey(keyLabel);
    if (key == null) return null;
    return HotKey(
      identifier: identifier,
      key: key,
      // 注意：这里绝不能传 null。hotkey_manager 的 macOS 插件会
      // `args["modifiers"] as! Array<String>`，收到 NSNull 直接崩。
      modifiers: modifiers,
      scope: HotKeyScope.system,
    );
  }

  @override
  String toString() => label;
}
