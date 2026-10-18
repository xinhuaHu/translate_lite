import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../app/app_host.dart';
import 'settings_page.dart';
import 'translate_page.dart';

class TranslateApp extends StatelessWidget {
  const TranslateApp({
    super.key,
    required this.host,
    this.openSettingsOnStart = false,
  });

  final AppHost host;
  final bool openSettingsOnStart;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'translate_lite',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1E6F9F),
      ),
      // Esc 放在根部：任何页面、任何焦点状态下都能收起窗口
      builder: (context, child) => CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              windowManager.hide(),
        },
        child: child!,
      ),
      home: openSettingsOnStart
          ? SettingsPage(host: host)
          : TranslatePage(host: host),
    );
  }
}
