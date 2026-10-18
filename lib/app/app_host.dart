import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../plugin/flutter_js_runtime.dart';
import '../plugin/plugin_loader.dart';
import '../translate/ai_presets.dart';
import '../translate/host_fetch.dart';
import '../translate/language_detector.dart';
import '../translate/languages.dart';
import '../translate/models.dart';
import '../translate/providers/ai_translate_provider.dart';
import '../translate/providers/bing_translate_provider.dart';
import '../translate/providers/google_translate_provider.dart';
import '../translate/translate_provider.dart';
import '../translate/translate_service.dart';
import 'host_config.dart';
import 'host_log.dart';
import 'plugin_seeder.dart';
import 'hotkey_spec.dart';
import 'screenshot_ocr.dart';
import 'selection_capture.dart';

/// 宿主：全局快捷键、剪贴板、托盘、窗口、日志都在这里。
/// provider 与 JS 插件只能通过 TranslateService / PluginContext 接触外界。
class AppHost with TrayListener, WindowListener {
  AppHost({HostConfig? config, String? pluginsDir})
    : config = config ?? HostConfig.load(),
      pluginsDir = pluginsDir ?? _defaultPluginsDir();

  final HostConfig config;
  final String pluginsDir;

  final ProviderRegistry registry = ProviderRegistry();
  final ValueNotifier<String> input = ValueNotifier<String>('');

  /// 抓不到文字时的提示，UI 用它显示「提示 / 如何解决」那一块。
  final ValueNotifier<String?> hint = ValueNotifier<String?>(null);

  /// 输入框内容是不是宿主塞进去的（划词/截图抓来的），
  /// 界面据此跳过自动翻译，避免同一次抓取被翻译两遍。
  bool inputFromHost = false;
  final ValueNotifier<String> output = ValueNotifier<String>('');
  final ValueNotifier<String> status = ValueNotifier<String>('就绪');
  final List<String> loadedPluginIds = <String>[];

  late final HostFetch fetch = HostFetch(
    policy: FetchPolicy(
      allowedHosts: defaultAllowedHosts(),
      timeout: const Duration(seconds: 20),
      maxBytes: 1024 * 1024,
    ),
    // 用户开了代理就跟着走，没有则直连
    proxy: config.proxy,
  );

  /// 默认放行：内置引擎 + 所有预设 AI 端点。
  static Set<String> defaultAllowedHosts() => <String>{
    GoogleTranslateProvider.host,
    BingTranslateProvider.host,
    for (final preset in kAiPresets)
      if (Uri.tryParse(preset.baseUrl)?.host case final String host) host,
  };

  late final TranslateService service = TranslateService(
    registry: registry,
    fetch: fetch,
  );

  /// 宿主日志，落盘到应用支持目录。
  final HostLog log = HostLog();

  /// 划词捕获，可在测试里替换。
  SelectionCapture selection = const SelectionCapture();

  /// 截图 OCR，可在测试里替换。
  ScreenshotOcr screenshot = const ScreenshotOcr();

  String selectedProviderId = 'google';

  static String _defaultPluginsDir() {
    final home = Platform.environment['HOME'] ?? '.';
    return '$home/Library/Application Support/translate_lite/plugins';
  }

  Future<void> start() async {
    selectedProviderId = config.providerId == 'auto'
        ? 'google'
        : config.providerId;
    registry.register(GoogleTranslateProvider(fetch: fetch));
    registry.register(BingTranslateProvider(fetch: fetch));
    registry.register(AiTranslateProvider(fetch: fetch));
    await _loadPlugins();
    await applyProviderConfigs();
    windowManager.addListener(this);
    trayManager.addListener(this);
  }

  Future<void> _loadPlugins() async {
    final loader = PluginLoader(
      runtime: FlutterJsRuntime(),
      fetch: fetch,
      logger: (message) {
        debugPrint('[plugin] $message');
        log.write('[plugin] $message');
      },
    );
    try {
      // 打包后用户目录里没有插件，先把内置示例铺过去，插件机制才不是空转
      final seeded = await PluginSeeder(loadAsset: rootBundle.load)
          .seed(pluginsDir);
      if (seeded > 0) {
        debugPrint('[plugin] 铺入内置插件 $seeded 个文件');
        log.write('[plugin] 铺入内置插件 $seeded 个文件');
      }
      final manifests = await loader.scan(pluginsDir);
      debugPrint(
        '[plugin] 发现 ${manifests.length} 个插件: ${manifests.map((m) => m.id).toList()}',
      );
      log.write(
        '[plugin] 发现 ${manifests.length} 个插件: ${manifests.map((m) => m.id).toList()}',
      );
      for (final manifest in manifests) {
        registry.register(
          await loader.load(
            pluginsDir,
            manifest,
            config:
                config.providerConfigs[manifest.id] ?? const <String, String>{},
          ),
        );
        loadedPluginIds.add(manifest.id);
      }
      log.write('[host] 就绪，provider=${registry.ids.toList()}');
      status.value =
          '内置 3 个 provider，插件 ${loadedPluginIds.length} 个'
          '${fetch.proxy == null ? ' · 直连' : ' · 代理 ${fetch.proxy!.url}'}';
    } on Object catch (e) {
      status.value = '插件加载失败：$e';
    }
  }

  /// 托盘延后到首帧之后再挂，太早挂状态项不会出现在菜单栏。
  /// 源语言，'auto' 表示自动检测。
  String get sourceLanguage => config.sourceLanguage;

  /// 目标语言下拉的当前值：开了自动换向就显示「自动选择」。
  String get targetMode =>
      config.autoSwitchLanguage ? 'auto' : config.targetLanguage;

  Future<void> setLanguages({String? source, String? targetMode}) async {
    if (source != null && source.isNotEmpty) config.sourceLanguage = source;
    if (targetMode != null && targetMode.isNotEmpty) {
      config.setTargetMode(targetMode);
    }
    config.save();
  }

  /// 交换翻译方向。自动检测没法当目标，交换后源语言回到自动检测。
  Future<void> swapLanguages() async {
    config.swapLanguages();
    config.save();
    status.value =
        '已交换方向：${languageLabel(config.sourceLanguage)} → '
        '${config.autoSwitchLanguage ? '自动选择' : languageLabel(config.targetLanguage)}';
  }

  /// 在系统文件管理器里定位日志文件。
  Future<void> revealLogFile() async {
    log.write('[host] 用户打开了日志位置');
    try {
      if (Platform.isMacOS) {
        await Process.run('open', <String>['-R', log.file.path]);
      } else if (Platform.isWindows) {
        await Process.run('explorer', <String>['/select,${log.file.path}']);
      } else {
        await Process.run('xdg-open', <String>[log.file.parent.path]);
      }
      status.value = '已打开日志位置';
    } on Object catch (e) {
      status.value = '打开失败：$e';
    }
  }

  /// 在系统文件管理器里定位配置文件。
  Future<void> revealConfigFile() async {
    final path = config.file.path;
    try {
      if (Platform.isMacOS) {
        await Process.run('open', <String>['-R', path]);
      } else if (Platform.isWindows) {
        await Process.run('explorer', <String>['/select,$path']);
      } else {
        await Process.run('xdg-open', <String>[config.file.parent.path]);
      }
      status.value = '已打开配置文件位置';
    } on Object catch (e) {
      status.value = '打开失败：$e';
    }
  }

  /// 用户可能填了任意 OpenAI 兼容端点，把它的域名也放进白名单。
  void refreshFetchPolicy() {
    final hosts = <String>{
      ...defaultAllowedHosts(),
      for (final provider in registry.all)
        for (final field in provider.configFields)
          if (field.key == 'baseUrl')
            if (Uri.tryParse(
                  config.providerConfigs[provider.id]?['baseUrl'] ?? '',
                )?.host
                case final String host)
              host,
    };
    fetch.policy = FetchPolicy(
      allowedHosts: hosts,
      timeout: fetch.policy.timeout,
      maxBytes: fetch.policy.maxBytes,
    );
  }

  /// AI 是否启用。关着就只用选中的引擎（默认 Google），不会偷偷走 AI。
  bool get aiEnabled => config.aiEnabled;

  /// 真正的执行顺序：开了 AI 就 AI 优先、失败回退到选中引擎；关了就只用选中引擎。
  List<String> get providerChain {
    if (!aiEnabled) return <String>[selectedProviderId];
    return <String>['ai', selectedProviderId];
  }

  /// 切 AI 开关并落盘。
  Future<void> setAiEnabled(bool enabled) async {
    config.aiEnabled = enabled;
    config.save();
    if (enabled && providerNeedsConfig('ai')) {
      status.value = 'AI 已启用，但还没填 API Key';
    } else {
      status.value = enabled ? '已切换到 AI 优先' : '已切回 $selectedProviderId';
    }
  }

  /// 界面上的引擎列表（AI 由开关控制，不在这里重复出现）。
  List<({String id, String label, bool needsConfig})> get providerOptions =>
      <({String id, String label, bool needsConfig})>[
        for (final provider in registry.all)
          if (provider.id != 'ai')
            (
              id: provider.id,
              label: provider.displayName,
              needsConfig: providerNeedsConfig(provider.id),
            ),
      ];

  bool needsConfigFor(String providerId) => providerNeedsConfig(providerId);

  /// 把已保存的配置注入所有 provider。
  Future<void> applyProviderConfigs() async {
    for (final provider in registry.all) {
      await provider.init(
        ProviderConfig(
          config.providerConfigs[provider.id] ?? const <String, String>{},
        ),
      );
    }
    refreshFetchPolicy();
  }

  /// 需要 apiKey 但还没填 —— UI 据此弹设置面板。
  bool providerNeedsConfig(String providerId) {
    final provider = registry.byId(providerId);
    if (provider == null || !provider.requiresApiKey) return false;
    final apiKey = config.providerConfigs[providerId]?['apiKey'];
    return apiKey == null || apiKey.isEmpty;
  }

  bool providerConfigured(String providerId) =>
      !providerNeedsConfig(providerId);

  Future<void> saveProviderConfig(
    String providerId,
    Map<String, String> values,
  ) async {
    config.providerConfigs[providerId] = Map<String, String>.from(values);
    config.save();
    await registry.byId(providerId)?.init(ProviderConfig(values));
    refreshFetchPolicy();
    status.value = '已保存 $providerId 配置';
  }

  /// 保存全局设置：目标语言、代理。代理改完立刻对新请求生效。
  Future<void> saveSettings({
    String? targetLanguage,
    String? proxyUrl,
    String? providerId,
    bool? autoSwitchLanguage,
    String? alternateLanguage,
  }) async {
    if (targetLanguage != null && targetLanguage.isNotEmpty) {
      config.targetLanguage = targetLanguage;
    }
    if (proxyUrl != null) {
      config.proxyUrl = proxyUrl.isEmpty ? null : proxyUrl;
      fetch.proxy = config.proxy;
    }
    if (providerId != null && providerId.isNotEmpty) {
      config.providerId = providerId;
      selectedProviderId = providerId;
    }
    if (autoSwitchLanguage != null) {
      config.autoSwitchLanguage = autoSwitchLanguage;
    }
    if (alternateLanguage != null && alternateLanguage.isNotEmpty) {
      config.alternateLanguage = alternateLanguage;
    }
    config.save();
    status.value =
        '设置已保存${config.proxy == null ? " · 直连" : " · 代理 ${config.proxy!.url}"}';
  }

  Future<void> setupTray() async {
    // Windows 的托盘只认 .ico；macOS 用单色模板图
    await trayManager.setIcon(
      Platform.isWindows ? 'assets/tray_icon.ico' : 'assets/tray_icon.png',
      isTemplate: !Platform.isWindows,
    );
    await trayManager.setToolTip('Translate Lite');
    await _refreshTrayMenu();
  }

  Future<void> _refreshTrayMenu() async {
    await trayManager.setContextMenu(
      Menu(
        items: <MenuItem>[
          MenuItem(
            key: 'translate_selection',
            label: '划词翻译（$activeHotkeyLabel）',
            onClick: (_) => unawaited(translateClipboard()),
          ),
          MenuItem(
            key: 'translate_screenshot',
            label: '截图翻译（${ocrHotkeyLabel.value}）',
            onClick: (_) => unawaited(translateScreenshot()),
          ),
          MenuItem(
            key: 'show',
            label: '显示窗口',
            onClick: (_) => unawaited(showWindow()),
          ),
          MenuItem(
            key: 'settings',
            label: '设置…',
            onClick: (_) => unawaited(showSettings()),
          ),
          MenuItem.separator(),
          MenuItem(
            key: 'quit',
            label: '退出 Translate Lite',
            onClick: (_) => unawaited(quit()),
          ),
        ],
      ),
    );
  }

  /// 当前生效的快捷键文本，UI 与托盘菜单都读它。用 notifier 是为了改完能立刻刷新界面。
  final ValueNotifier<String> hotkeyLabel = ValueNotifier<String>(
    HotkeySpec.defaultLabel,
  );

  /// 截图翻译的快捷键，界面与托盘菜单都读它。
  final ValueNotifier<String> ocrHotkeyLabel = ValueNotifier<String>(
    HotkeySpec.defaultOcrLabel,
  );

  String get activeHotkeyLabel => hotkeyLabel.value;

  Future<void> registerHotKeys() async {
    await hotKeyManager.unregisterAll();
    debugPrint('[hotkey] 配置原文="${config.hotkey}" / "${config.ocrHotkey}"');
    await _registerOne(
      raw: config.hotkey,
      fallback: HotkeySpec.defaultLabel,
      identifier: 'translate-selection',
      onPressed: translateClipboard,
      label: hotkeyLabel,
    );
    await _registerOne(
      raw: config.ocrHotkey,
      fallback: HotkeySpec.defaultOcrLabel,
      identifier: 'translate-screenshot',
      onPressed: translateScreenshot,
      label: ocrHotkeyLabel,
    );
  }

  Future<void> _registerOne({
    required String raw,
    required String fallback,
    required String identifier,
    required Future<void> Function() onPressed,
    required ValueNotifier<String> label,
  }) async {
    final spec = HotkeySpec.parse(raw) ?? HotkeySpec.parse(fallback);
    final hotKey = spec?.toHotKey(identifier: identifier);
    if (spec == null || hotKey == null) {
      status.value = '快捷键无法识别：$raw';
      return;
    }
    try {
      await hotKeyManager.register(
        hotKey,
        keyDownHandler: (_) => unawaited(onPressed()),
      );
      label.value = spec.label;
      debugPrint('[hotkey] 已注册 $identifier -> ${spec.label}');
    } on Object catch (e) {
      debugPrint('[hotkey] 注册失败 ${spec.label}: $e');
      status.value = '快捷键注册失败（可能被别的应用占用）：$e';
    }
  }

  /// 截图 OCR 翻译：框选屏幕区域 -> 离线识别 -> 翻译。
  Future<void> translateScreenshot() async {
    hint.value = null;
    status.value = '截图识别中…';
    final text = await screenshot.captureAndRecognize();
    if (text.isEmpty) {
      await showWindow();
      status.value = '截图没有识别到文字';
      hint.value = '截图 OCR 没有取到文字，可能框选区域里没有可识别的文本';
      return;
    }
    debugPrint('[ocr] 识别到 ${text.length} 个字符');
    log.write('[ocr] 识别到 ${text.length} 个字符');
    await showWindow();
    inputFromHost = true;
    input.value = text;
    await translateText(text, scene: TranslateScene.ocr);
  }

  /// 当前生效的 HotKey，录制的初始值用它。
  HotKey? currentHotKey({bool ocr = false}) => HotkeySpec.parse(
    ocr ? ocrHotkeyLabel.value : activeHotkeyLabel,
  )?.toHotKey(identifier: ocr ? 'translate-screenshot' : 'translate-selection');

  /// 录制快捷键期间先注销，避免按到旧组合键又把翻译触发一遍。
  Future<void> suspendHotkeys() => hotKeyManager.unregisterAll();

  /// 改快捷键：先落盘再注册，注册失败要把旧的装回去。
  Future<bool> updateHotkey(String raw, {bool ocr = false}) async {
    final spec = HotkeySpec.parse(raw);
    if (spec == null) {
      status.value = '快捷键格式不对：$raw';
      return false;
    }
    await hotKeyManager.unregisterAll();
    final identifier = ocr ? 'translate-screenshot' : 'translate-selection';
    final hotKey = spec.toHotKey(identifier: identifier);
    if (hotKey == null) {
      status.value = '不认识这个键：${spec.keyLabel}';
      return false;
    }
    try {
      await hotKeyManager.register(
        hotKey,
        keyDownHandler: (_) =>
            unawaited(ocr ? translateScreenshot() : translateClipboard()),
      );
    } on Object catch (e) {
      status.value = '快捷键注册失败（可能被别的应用占用）：$e';
      await registerHotKeys();
      return false;
    }
    if (ocr) {
      config.ocrHotkey = spec.label;
      ocrHotkeyLabel.value = spec.label;
    } else {
      config.hotkey = spec.label;
      hotkeyLabel.value = spec.label;
    }
    config.save();
    await _refreshTrayMenu();
    status.value = '快捷键已改为 ${spec.label}';
    return true;
  }

  /// 快捷键入口：先划词，划不到再退回剪贴板。
  ///
  /// 顺序很关键：划词必须在我们抢焦点之前，读剪贴板则要先把窗口激活，
  /// 两者要求相反，所以这里分两条路走。
  Future<void> translateClipboard() async {
    var source = 'selection';
    var text = await selection.capture();

    if (text.isEmpty) {
      source = 'clipboard';
      await showWindow();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      text = await _readClipboardText();
      if (text.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        text = await _readClipboardText();
      }
    }

    debugPrint('[capture] 来源=$source 字符数=${text.length}');
    log.write('[capture] 来源=$source 字符数=${text.length}');
    if (text.isEmpty) {
      await showWindow();
      status.value = '没抓到文字';
      hint.value = '划词翻译没有获取到文本';
      return;
    }
    hint.value = null;

    await showWindow();
    inputFromHost = true;
    input.value = text;
    await translateText(text, scene: TranslateScene.selection);
  }

  Future<String> _readClipboardText() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      return data?.text?.trim() ?? '';
    } on Object catch (e) {
      debugPrint('[clipboard] 读取失败: $e');
      return '';
    }
  }

  /// 宿主侧统一入口，UI 与快捷键都走这里。
  Future<void> translateText(
    String text, {
    String? providerId,
    TranslateScene scene = TranslateScene.manual,
  }) async {
    if (input.value != text) input.value = text;
    final id = providerId ?? selectedProviderId;
    final router = LanguageRouter(
      target: config.targetLanguage,
      alternate: config.alternateLanguage,
      autoSwitch: config.autoSwitchLanguage,
    );
    final decision = router.resolve(
      text,
      sourceLanguage: config.sourceLanguage,
    );
    status.value =
        '翻译中…（$id · '
        '${languageLabel(decision.guess.code)}→${languageLabel(decision.to)}）';
    try {
      final request = TranslateRequest(
        text: text,
        from: decision.from,
        to: decision.to,
        scene: scene,
      );
      final result = await service.translateWithFallback(
        providerChain,
        scene == TranslateScene.ocr
            ? request.replaceText(TranslateService.normalizeOcrText(text))
            : request,
        skip: needsConfigFor,
      );
      output.value = result.text;
      log.write(
        '[translate] provider=${result.providerId} '
        '${languageLabel(decision.from)}->${languageLabel(decision.to)} '
        'chars=${text.length} cached=${result.fromCache} '
        'chunks=${result.chunkCount}',
      );
      debugPrint('[translate] provider=${result.providerId}');
      status.value =
          '${result.providerId} · '
          '${languageLabel(decision.from)}→${languageLabel(decision.to)}'
          '${decision.switched ? "（自动换向）" : ""}'
          '${result.fromCache ? " · 缓存" : ""}'
          '${result.chunkCount > 1 ? " · ${result.chunkCount} 块" : ""}';
    } on TranslateException catch (e) {
      log.write('[translate] 失败 ${e.code}: ${e.message}');
      status.value = e.code == 'missing_api_key'
          ? '${e.message}，请先在设置里填写'
          : '失败：${e.message}';
    }
  }

  /// 直接打开设置页（托盘菜单与外部调用都用它）。
  Future<void> showSettings() async {
    await showWindow();
    settingsRequested.value++;
  }

  /// 请求跳到设置页的信号，界面监听它做跳转。
  final ValueNotifier<int> settingsRequested = ValueNotifier<int>(0);

  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> hideWindow() => windowManager.hide();

  Future<void> quit() async {
    status.value = '正在退出…';
    try {
      await hotKeyManager.unregisterAll();
    } on Object catch (_) {
      // 退出流程里失败不阻塞
    }
    try {
      await trayManager.destroy();
    } on Object catch (_) {
      // 同上
    }
    try {
      await windowManager.destroy();
    } on Object catch (_) {
      // 同上
    }
    // 兜底：窗口销毁在某些平台不一定会结束进程，这里直接退出，
    // 免得用户只能去任务管理器里杀进程。
    await Future<void>.delayed(const Duration(milliseconds: 150));
    exit(0);
  }

  @override
  void onWindowClose() => unawaited(hideWindow());

  /// 右键弹菜单：三个平台都得自己调。
  ///
  /// tray_manager 的 macOS 实现里 `setContextMenu` 只是把菜单存起来，
  /// 只有 `popUpContextMenu` 才会真正挂到状态项并弹出来；
  /// Windows/Linux 同样只发事件不弹菜单。
  @override
  void onTrayIconRightMouseDown() => unawaited(trayManager.popUpContextMenu());

  /// 左键：直接亮窗口。
  @override
  void onTrayIconMouseDown() => unawaited(showWindow());

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    debugPrint('[tray] 点击了菜单项: ${menuItem.key}');
    if (menuItem.key == 'quit') unawaited(quit());
  }
}
