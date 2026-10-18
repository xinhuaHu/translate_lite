import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 截图 + OCR。
///
/// 截图沿用系统自带的选择框（`screencapture -i`，沙箱里可用），
/// 识别交给原生 macOS Vision（离线，离线也能用，不消耗任何额度）。
class ScreenshotOcr {
  const ScreenshotOcr({this.channel = const MethodChannel('ftl/screenshot')});

  final MethodChannel channel;

  /// 直接识别一个图片文件（调试与测试用）。
  Future<String> recognizeFile(String path) async {
    try {
      final text = await channel.invokeMethod<String>(
        'recognizeFile',
        <String, String>{'path': path},
      );
      return text?.trim() ?? '';
    } on PlatformException catch (e) {
      debugPrint('[ocr] 识别失败: ${e.message}');
      return '';
    } on MissingPluginException {
      return '';
    }
  }

  /// 让用户框选一块屏幕区域，返回识别出的文字；取消或失败返回空串。
  Future<String> captureAndRecognize() async {
    if (!Platform.isMacOS) return '';
    final dir = Directory.systemTemp.createTempSync('ftl_ocr_');
    final path = '${dir.path}/shot.png';
    try {
      final run = await Process.run('screencapture', <String>[
        '-i',
        '-x',
        path,
      ]);
      if (run.exitCode != 0 || !File(path).existsSync()) {
        debugPrint('[ocr] 截图取消或失败 exit=${run.exitCode}');
        return '';
      }
      final text = await channel.invokeMethod<String>(
        'recognizeFile',
        <String, String>{'path': path},
      );
      return text?.trim() ?? '';
    } on PlatformException catch (e) {
      debugPrint('[ocr] 识别失败: ${e.message}');
      return '';
    } on MissingPluginException {
      debugPrint('[ocr] 原生通道未注册');
      return '';
    } finally {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // 清理失败无所谓
      }
    }
  }
}
