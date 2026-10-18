import 'models.dart';

/// 统一翻译接口：内置翻译与 JS 插件共用。
///
/// 契约：接收文本 -> 调用翻译 API -> 返回文本。
/// provider 禁止访问文件、进程、系统 API；网络必须走 HostFetch。
abstract class TranslateProvider {
  /// 唯一标识，也是插件目录名（`plugins/<id>/`）。
  String get id;

  String get displayName;

  /// 是否需要 apiKey 等敏感配置。
  bool get requiresApiKey => false;

  /// 设置面板要展示的字段。空表示无需配置。
  List<ConfigField> get configFields => const <ConfigField>[];

  /// 注入配置，宿主在加载后调用一次。
  Future<void> init(ProviderConfig config) async {}

  Future<TranslateResult> translate(TranslateRequest request);

  Future<void> dispose() async {}
}

class ProviderRegistry {
  final Map<String, TranslateProvider> _providers =
      <String, TranslateProvider>{};

  void register(TranslateProvider provider) {
    _providers[provider.id] = provider;
  }

  void unregister(String id) {
    _providers.remove(id);
  }

  TranslateProvider? byId(String id) => _providers[id];

  List<TranslateProvider> get all =>
      List<TranslateProvider>.unmodifiable(_providers.values);

  Iterable<String> get ids => _providers.keys;

  Future<void> disposeAll() async {
    for (final provider in _providers.values.toList(growable: false)) {
      await provider.dispose();
    }
    _providers.clear();
  }
}
