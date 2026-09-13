# Translate Lite

划词 / 截图翻译的桌面工具。全局快捷键取词，离线 OCR，Google / Bing / AI 多引擎，支持 JS 插件扩展。

## 功能

| 功能 | 说明 |
|---|---|
| 划词翻译 | 选中任意文字按默认 `⌘⇧T`，宿主模拟一次 `⌘C` 抓取选区后翻译 |
| 截图翻译 | 按默认 `⌘⇧O`，框选屏幕区域，走系统 Vision **离线 OCR**，再翻译 |
| 翻译引擎 | Google（免密钥）/ Bing / OpenAI 兼容（gpt-4o-mini 等）/ JS 插件 |
| 自动换向 | 源语言与目标语言相同时自动切换方向（中→英、英→中，备用语言可配） |
| 语言选择 | 源语言／目标语言各 14 种常用语言，支持「自动检测」「自动选择」 |
| 网络代理 | 设置面板可配，改完立即生效 |
| 托盘常驻 | **左键**弹出窗口，**右键**弹菜单（划词/截图翻译、显示窗口、设置…、退出）；三个平台都是我们主动调起菜单 |
| 窗口置顶 | 左上角图钉按钮 |

## 环境要求

- Flutter 3.47+ / Dart 3.13+
- **macOS**：Xcode + CocoaPods（`brew install cocoapods`）
- 首次使用需在「系统设置 → 隐私与安全性」里授权：
  - **辅助功能**：划词翻译要模拟 `⌘C`
  - **屏幕录制**：截图翻译要抓屏
  - **输入监控**（如提示）：全局快捷键

## 开发

```bash
flutter pub get
flutter run -d macos      # 调试运行
flutter analyze           # 静态检查
flutter test              # 单元 + widget 测试
```

调试开关（环境变量）：

```bash
FTL_START=window   # 启动就显示窗口（默认 tray：只挂托盘）
FTL_START=settings # 直接进设置面板
FTL_POS=20,140     # 指定窗口初始位置
```

实时网络测试（默认跳过）：

```bash
export https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890   # 换成你自己的代理端口
FTL_LIVE=1 flutter test test/integration/live_translate_test.dart
```

## 打包

### macOS

```bash
flutter build macos --release
# 产物：build/macos/Build/Products/Release/Translate Lite.app
```

- 首次构建会自动 `pod install`；GitHub 不通时先 `export https_proxy=...`
- 自己用：直接 `open` 即可
- 分发：需要签名与公证，否则对方要右键「打开」才能绕过 Gatekeeper

```bash
codesign --deep --force --sign "Developer ID Application: <你的证书>" "Translate Lite.app"
ditto -c -k --keepParent "Translate Lite.app" "Translate Lite.zip"
xcrun notarytool submit "Translate Lite.zip" --keychain-profile <profile> --wait
xcrun stapler staple "Translate Lite.app"
```

### Windows

```bash
flutter build windows --release
# 产物：build\windows\x64\runner\Release\
```

- 需要 Visual Studio 2022，勾选「使用 C++ 的桌面开发」
- 把 `Release` 目录整体拷走即可运行；要安装包可再用 Inno Setup 或 MSIX

### Linux

```bash
flutter build linux --release
# 产物：build/linux/x64/release/bundle/
```

- 依赖：`clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev`
- 打包 deb / AppImage 可配合 `flutter_distributor` 或 `linuxdeploy`

### 平台能力差异（重要）

| 能力 | macOS | Windows | Linux |
|---|---|---|---|
| 全局快捷键 | ✅ 已验 | ✅ 代码就绪，**未编译验证** | ✅ 代码就绪，未验 |
| 托盘 / 窗口控制 | ✅ 已验 | ✅ 代码就绪，未验 | ✅ 代码就绪，未验 |
| 划词捕获 | ✅ 原生（模拟 ⌘C），已验 | ✅ 原生（SendInput Ctrl+C），**未编译验证** | ⬜ 待补 |
| 截图 OCR | ✅ 系统 Vision，离线，已验 | ⬜ 待补 | ⬜ 待补 |
| 引擎 / 插件 / 缓存 / 分块 | ✅ 已验 | ✅ 纯 Dart，未验 | ✅ 纯 Dart，未验 |

翻译核心是纯 Dart，三平台逻辑一致；差异只在原生能力那一层。**除 macOS 外，其余平台我只写了代码，没有编译运行过**，这点不含糊。

## 目录结构

```
lib/translate/   翻译核心：provider 接口、内置引擎、缓存、分块、语言识别、受控 fetch、代理
lib/plugin/      插件沙箱：manifest 校验、JS 运行时抽象、flutter_js 适配、受控 globals
lib/app/         宿主：托盘、窗口、快捷键、配置存储、日志、划词捕获、截图 OCR、插件铺入
lib/ui/          界面：翻译页、设置页、语言条、共享视觉组件
assets/plugins/  随包内置的示例插件（首次启动会铺到用户插件目录）
macos/Runner/    原生侧：划词 ⌘C 注入、Vision OCR 通道
windows/runner/  原生侧：划词 SendInput Ctrl+C（未编译验证）
```

### 插件放在哪

- 内置：`assets/plugins/<id>/`，**首次启动自动复制**到用户插件目录
- 运行时可编辑：`<应用支持目录>/plugins/<id>/`（macOS 在沙箱容器里，设置页「打开配置」所在目录的上一级）
- 只在目标目录不存在时复制，你改过的插件不会被覆盖

### 日志

- 位置：`<应用支持目录>/logs/app.log`，设置页有「打开日志」按钮
- 内容：插件加载、快捷键注册、划词/截图抓取结果、翻译失败原因
- 超 1MB 滚动一份 `.1`，写失败不影响主流程

### 一些已知边界

- 翻译缓存只在内存里，重启后失效
- 引擎需要 API Key 的（Bing / AI）在设置面板填；Google 免密钥
- macOS 分发需要自行签名与公证，否则对方要右键打开

## 架构约束

1. Flutter/Dart 负责系统能力：全局快捷键、划词、OCR、托盘、窗口、配置、代理、日志
2. 插件只负责「收文本 → 调 API → 回文本」，不碰系统能力
3. 内置引擎与 JS 插件统一实现 `TranslateProvider`
4. JS 插件跑在沙箱里，宿主只注入受控 `fetchText` / `config` / `log`
5. 插件目录：`plugins/<id>/manifest.json` + `index.js`
6. OCR 结果带 `scene: "ocr"` 交给引擎，插件可自行纠错
7. 禁止直接 eval，插件拿不到文件、进程、系统 API
8. 宿主对 fetch 加超时、域名白名单、返回大小限制

## JS 插件

`plugins/example-echo/manifest.json`：

```json
{
  "id": "example-echo",
  "name": "Echo 示例插件",
  "version": "1.0.0",
  "entry": "index.js",
  "translateFunction": "translate",
  "permissions": { "network": [], "timeoutMs": 5000, "maxResponseChars": 131072 },
  "config": [{ "key": "prefix", "label": "返回前缀", "default": "echo: " }]
}
```

`index.js`：

```js
function translate(text, ctx) {          // ctx: { from, to, scene }
  log('translate -> ' + ctx.to);          // 打到宿主日志
  return { text: (config.prefix || '') + text, detectedSource: null };
}
```

沙箱里可用的全局只有 `fetchText(url, opts)` / `config` / `log` / `pluginId`；
`require`、`process`、`fetch` 都是 `undefined`，联网必须走宿主白名单。

## 配置文件

macOS（应用开了沙箱，路径在容器里）：

```
~/Library/Containers/com.lan.translate.flutterTranslateLite/Data/Library/Application Support/translate_lite/config.json
```

设置面板底部有「打开位置」按钮，不用手敲路径。字段：

```json
{
  "proxy": "http://127.0.0.1:7890",
  "provider": "google",
  "sourceLanguage": "auto",
  "targetLanguage": "zh-CN",
  "autoSwitch": true,
  "alternate": "en",
  "hotkey": "meta+shift+T",
  "ocrHotkey": "meta+shift+O",
  "providerConfig": { "ai": { "apiKey": "sk-...", "model": "gpt-4o-mini" } }
}
```

快捷键字符串写法：`meta+shift+T`、`ctrl+alt+D`、`cmd+option+P`；
修饰键认 `meta/cmd/command`、`ctrl/control`、`alt/option`、`shift`，主键忽略大小写与空格。

## 省 token 策略

- 输入超过 3000 字符先分块翻译再合并
- `max_tokens` 默认 800，硬上限 1500
- 相同文本 + 语言 + 引擎 + 模型 + prompt 命中缓存直接返回
- 只发必要上下文，不带历史对话
- OCR 文本先本地轻量纠错（合行内硬换行、去零宽字符）再送引擎
- 固定短 prompt 模板，不动态拼接长说明

## 许可证

[MIT](LICENSE) © 2026 Xinhua Hu

选它的理由：最宽松、生态里最通用，别人拿去用或改都不需要额外沟通。
如果你更在意专利授权条款，可以换成 Apache-2.0，说一声我改。

第三方依赖（flutter_js / tray_manager / window_manager / hotkey_manager 等）
各自遵循自己的许可，不在此仓库范围内。
