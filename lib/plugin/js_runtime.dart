import '../translate/models.dart';

/// 沙箱句柄。宿主只通过它 evaluate 源码与调用导出函数。
abstract class JsSandbox {
  Future<void> evaluate(String source);

  Future<Object?> call(String functionName, List<Object?> args);

  Future<void> close();
}

/// JS 运行时抽象。真实实现是 QuickJS / flutter_js，
/// 本接口的存在是为了让插件系统不依赖具体引擎。
///
/// 安全约定：沙箱内只注入 globals 中的能力对象，
/// 不提供 require / eval / 文件 / 进程 / 系统 API。
abstract class JsRuntime {
  String get engineName;

  bool get isAvailable;

  Future<JsSandbox> createSandbox({
    required String pluginId,
    required Map<String, Object?> globals,
  });

  Future<void> dispose();
}

/// 未绑定引擎时的占位实现：报清晰错误，而不是静默失败。
class UnboundJsRuntime implements JsRuntime {
  const UnboundJsRuntime();

  @override
  String get engineName => 'unbound';

  @override
  bool get isAvailable => false;

  @override
  Future<JsSandbox> createSandbox({
    required String pluginId,
    required Map<String, Object?> globals,
  }) async {
    throw TranslateException(
      'JS 引擎未绑定，无法加载插件 $pluginId；需要引入 quickjs 系依赖',
      code: 'js_engine_unbound',
    );
  }

  @override
  Future<void> dispose() async {}
}
