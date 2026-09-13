import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 划词捕获：让宿主模拟一次 ⌘C，把别处选中的文字取回来。
///
/// 需要 macOS「辅助功能」权限。没有权限时 CGEvent 会被系统丢掉，
/// 这里静默返回空串，由调用方退回「读剪贴板」。
class SelectionCapture {
  const SelectionCapture({this.channel = const MethodChannel('ftl/selection')});

  final MethodChannel channel;

  Future<String> capture() async {
    try {
      final text = await channel.invokeMethod<String>('copySelection');
      return text?.trim() ?? '';
    } on PlatformException catch (e) {
      debugPrint('[selection] 捕获失败: ${e.message}');
      return '';
    } on MissingPluginException {
      debugPrint('[selection] 原生通道未注册');
      return '';
    }
  }
}
