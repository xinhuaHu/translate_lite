import 'package:translate_lite/plugin/js_runtime.dart';

typedef FakeHandler = Future<Object?> Function(
  String functionName,
  List<Object?> args,
  Map<String, Object?> globals,
);

/// 测试替身：用 Dart 回调冒充实插件脚本，用来验证宿主注入与返回值解析。
class FakeJsRuntime implements JsRuntime {
  FakeJsRuntime(this.handler);

  final FakeHandler handler;
  final List<String> evaluatedSources = <String>[];

  @override
  String get engineName => 'fake';

  @override
  bool get isAvailable => true;

  @override
  Future<JsSandbox> createSandbox({
    required String pluginId,
    required Map<String, Object?> globals,
  }) async {
    return _FakeSandbox(handler, globals, evaluatedSources);
  }

  @override
  Future<void> dispose() async {}
}

class _FakeSandbox implements JsSandbox {
  _FakeSandbox(this.handler, this.globals, this.evaluatedSources);

  final FakeHandler handler;
  final Map<String, Object?> globals;
  final List<String> evaluatedSources;
  bool closed = false;

  @override
  Future<void> evaluate(String source) async => evaluatedSources.add(source);

  @override
  Future<Object?> call(String functionName, List<Object?> args) =>
      handler(functionName, args, globals);

  @override
  Future<void> close() async => closed = true;
}
