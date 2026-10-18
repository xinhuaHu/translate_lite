import '../translate/host_fetch.dart';
import '../translate/models.dart';
import '../translate/translate_provider.dart';
import 'js_runtime.dart';
import 'plugin_context.dart';
import 'plugin_manifest.dart';

/// 把 JS 插件包成 TranslateProvider，宿主侧一视同仁。
class JsTranslateProvider extends TranslateProvider {
  JsTranslateProvider({
    required this.manifest,
    required this.source,
    required this.runtime,
    required this.fetch,
    this.logger,
  });

  final PluginManifest manifest;

  /// index.js 源码，由 loader 读取。
  final String source;
  final JsRuntime runtime;
  final HostFetch fetch;
  final void Function(String message)? logger;

  JsSandbox? _sandbox;
  PluginContext? _context;
  Map<String, String> _config = const <String, String>{};

  @override
  String get id => manifest.id;

  @override
  String get displayName => manifest.name;

  @override
  bool get requiresApiKey => manifest.configFields.any((field) => field.secret);

  @override
  List<ConfigField> get configFields => manifest.configFields;

  List<String> get logs => _context?.logMessages ?? const <String>[];

  @override
  Future<void> init(ProviderConfig config) async {
    _config = <String, String>{
      for (final field in manifest.configFields)
        field.key: config[field.key] ?? field.defaultValue ?? '',
    };
  }

  @override
  Future<TranslateResult> translate(TranslateRequest request) async {
    final sandbox = await _ensureSandbox();
    final raw = await sandbox.call(manifest.translateFunction, <Object?>[
      request.text,
      <String, Object?>{
        'from': request.from,
        'to': request.to,
        'scene': request.scene.name,
      },
    ]);

    if (raw is String) {
      return TranslateResult(text: raw, providerId: id);
    }
    if (raw is Map) {
      final text = raw['text'];
      if (text is! String) {
        throw TranslateException('插件 $id 返回缺少 text 字段', code: 'bad_payload');
      }
      final detected = raw['detectedSource'];
      return TranslateResult(
        text: text,
        providerId: id,
        detectedSource: detected is String ? detected : null,
      );
    }
    throw TranslateException(
      '插件 $id 返回类型非法: ${raw.runtimeType}',
      code: 'bad_payload',
    );
  }

  Future<JsSandbox> _ensureSandbox() async {
    final existing = _sandbox;
    if (existing != null) return existing;

    final context = PluginContext(
      manifest: manifest,
      fetch: fetch,
      config: _config,
      logger: logger,
    );
    final sandbox = await runtime.createSandbox(
      pluginId: manifest.id,
      globals: context.globals,
    );
    await sandbox.evaluate(source);
    _context = context;
    _sandbox = sandbox;
    return sandbox;
  }

  @override
  Future<void> dispose() async {
    final sandbox = _sandbox;
    _sandbox = null;
    _context = null;
    await sandbox?.close();
  }
}
