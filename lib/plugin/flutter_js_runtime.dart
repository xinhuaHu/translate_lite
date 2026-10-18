import 'dart:async';
import 'dart:convert';

import 'package:flutter_js/flutter_js.dart';

import '../translate/models.dart';
import 'js_runtime.dart';

/// flutter_js 实现的沙箱运行时。
/// macOS / iOS 走系统 JavaScriptCore，其余平台走 QuickJS。
///
/// 关键：禁用 flutter_js 自带的 xhr/fetch，
/// 插件联网只能走宿主注入的 `fetchText`，白名单与超时由宿主把关。
class FlutterJsRuntime implements JsRuntime {
  FlutterJsRuntime({this.callTimeout = const Duration(seconds: 20)});

  final Duration callTimeout;

  @override
  String get engineName => 'flutter_js';

  @override
  bool get isAvailable => true;

  @override
  Future<JsSandbox> createSandbox({
    required String pluginId,
    required Map<String, Object?> globals,
  }) async {
    final runtime = getJavascriptRuntime(xhr: false);
    final sandbox = FlutterJsSandbox(
      runtime,
      pluginId: pluginId,
      globals: globals,
      callTimeout: callTimeout,
    );
    sandbox.bootstrap();
    return sandbox;
  }

  @override
  Future<void> dispose() async {}
}

class FlutterJsSandbox implements JsSandbox {
  FlutterJsSandbox(
    this._runtime, {
    required this.pluginId,
    required this.globals,
    required this.callTimeout,
  });

  final JavascriptRuntime _runtime;
  final String pluginId;
  final Map<String, Object?> globals;
  final Duration callTimeout;
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};

  /// 注册宿主通道并注入全局对象。必须在 evaluate 插件源码前调用。
  void bootstrap() {
    _runtime.onMessage('host.log', (dynamic args) {
      final log = globals['log'];
      if (log is void Function(String)) log(args?.toString() ?? '');
    });

    _runtime.onMessage('host.fetch', (dynamic args) {
      unawaited(_handleFetch(args));
    });

    _runtime.evaluate(_bootstrapScript());
  }

  @override
  Future<void> evaluate(String source) async {
    final result = _runtime.evaluate(source);
    if (result.isError) {
      throw TranslateException(
        '插件 $pluginId 加载失败: ${result.stringResult}',
        code: 'js_error',
      );
    }
  }

  @override
  Future<Object?> call(String functionName, List<Object?> args) async {
    // 注意：macOS 上 flutter_js 的 evaluateAsync 只是 Future.value(evaluate(...))，
    // 不会等待 Promise，必须显式走 handlePromise。
    final code =
        'globalThis.__hostCallJson(${jsonEncode(functionName)}, ${jsonEncode(jsonEncode(args))})';
    try {
      final raw = _runtime.evaluate(code);
      if (raw.isError) {
        throw TranslateException(
          '插件 $pluginId 执行异常: ${raw.stringResult}',
          code: 'js_error',
        );
      }
      final resolved = await _runtime.handlePromise(raw).timeout(callTimeout);
      final envelope = jsonDecode(resolved.stringResult);
      if (envelope is! Map || envelope['ok'] != true) {
        final message = envelope is Map
            ? envelope['error']
            : resolved.stringResult;
        throw TranslateException(
          '插件 $pluginId 执行异常: $message',
          code: 'js_error',
        );
      }
      return envelope['value'];
    } on TranslateException {
      rethrow;
    } on TimeoutException {
      throw TranslateException('插件 $pluginId 调用超时', code: 'timeout');
    } catch (e) {
      throw TranslateException('插件 $pluginId 执行异常: $e', code: 'js_error');
    }
  }

  /// JS 侧发起 fetch：宿主完成后再回灌结果，避免阻塞主 isolate。
  /// 注意：JSC 桥接会把 JSON 字符串直接解成 Map 传进来，两种形态都要兼容。
  Future<void> _handleFetch(dynamic rawArgs) async {
    final Map<String, dynamic> payload;
    if (rawArgs is Map) {
      payload = rawArgs.cast<String, dynamic>();
    } else if (rawArgs is String) {
      final decoded = jsonDecode(rawArgs);
      if (decoded is! Map) return;
      payload = decoded.cast<String, dynamic>();
    } else {
      return;
    }
    final id = payload['id'];
    if (id is! int) return;

    final completer = Completer<Object?>();
    _pending[id] = completer;
    try {
      final fetcher = globals['fetchText'];
      if (fetcher is! Function) {
        throw TranslateException('宿主未注入 fetchText', code: 'missing_fetch');
      }
      final options = payload['opts'];
      final result = await (fetcher as dynamic)(
        payload['url'],
        options is Map ? options.cast<String, Object?>() : <String, Object?>{},
      );
      _settle(id, true, '${result ?? ''}');
    } catch (e) {
      _settle(id, false, e.toString());
    } finally {
      _pending.remove(id);
      if (!completer.isCompleted) completer.complete();
    }
  }

  void _settle(int id, bool ok, String payload) {
    final code = 'globalThis.__hostSettle($id, $ok, ${jsonEncode(payload)})';
    try {
      _runtime.evaluate(code);
    } on Object {
      // 沙箱已销毁时忽略
    }
  }

  String _bootstrapScript() =>
      '''
globalThis.pluginId = ${jsonEncode(pluginId)};
globalThis.config = ${jsonEncode(globals['config'] ?? const <String, String>{})};
globalThis.__hostPending = {};
globalThis.__hostSeq = 0;
globalThis.log = function (message) { sendMessage('host.log', JSON.stringify(String(message))); };
globalThis.fetchText = function (url, options) {
  var id = ++globalThis.__hostSeq;
  return new Promise(function (resolve, reject) {
    globalThis.__hostPending[id] = { resolve: resolve, reject: reject };
    sendMessage('host.fetch', JSON.stringify({ id: id, url: String(url), opts: options || {} }));
  });
};
globalThis.__hostSettle = function (id, ok, payload) {
  var pending = globalThis.__hostPending[id];
  if (!pending) return;
  delete globalThis.__hostPending[id];
  if (ok) { pending.resolve(payload); } else { pending.reject(new Error(payload)); }
};
globalThis.__hostCall = function (name, argsJson) {
  var fn = globalThis[name];
  if (typeof fn !== 'function') { return Promise.reject(new Error('missing export: ' + name)); }
  return Promise.resolve(fn.apply(null, JSON.parse(argsJson)));
};
globalThis.__hostCallJson = function (name, argsJson) {
  return globalThis.__hostCall(name, argsJson).then(
    function (value) { return { ok: true, value: value === undefined ? null : value }; },
    function (error) {
      var message = (error && error.message) ? String(error.message) : String(error);
      return { ok: false, error: message };
    }
  );
};
''';

  @override
  Future<void> close() async {
    _pending.clear();
    _runtime.dispose();
  }
}
