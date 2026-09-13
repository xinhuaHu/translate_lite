import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app_host.dart';
import 'ui/translate_app.dart';

/// 启动位置，调试用：
///   FTL_START=window   启动就把窗口显示出来
///   FTL_START=settings 直接进设置面板
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  final startAt = Platform.environment['FTL_START'] ?? 'tray';
  final showOnStart = startAt != 'tray';

  const windowOptions = WindowOptions(
    size: Size(460, 470),
    center: true,
    title: 'translate_lite',
    titleBarStyle: TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );

  // 托盘应用：默认启动后藏起来，等快捷键或托盘点开
  windowManager.waitUntilReadyToShow(windowOptions, () async {
    if (showOnStart) {
      await windowManager.show();
      await windowManager.focus();
      // 调试用：FTL_POS=20,120 把窗口挪到指定位置，排查指针干扰
      final pos = Platform.environment['FTL_POS'];
      if (pos != null && pos.contains(',')) {
        final parts = pos.split(',');
        final dx = double.tryParse(parts[0]);
        final dy = double.tryParse(parts[1]);
        if (dx != null && dy != null) {
          await windowManager.setPosition(Offset(dx, dy));
        }
      }
    } else {
      await windowManager.hide();
    }
  });

  // 关窗只隐藏，不退出进程
  await windowManager.setPreventClose(true);

  final host = AppHost();
  await host.start();
  runApp(TranslateApp(host: host, openSettingsOnStart: startAt == 'settings'));

  // 等首帧画完再挂托盘与全局快捷键
  await Future<void>.delayed(const Duration(milliseconds: 500));
  await host.setupTray();
  await host.registerHotKeys();
}
