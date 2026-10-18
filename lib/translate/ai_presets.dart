/// 常见 AI 服务商的接入参数。
///
/// 全部走 OpenAI 兼容的 `/chat/completions`，所以只要换 baseUrl + model 就能用，
/// 不用为每家写一套适配。参考了不少开源翻译工具的做法（各自都提供自定义 api base）。
class AiPreset {
  const AiPreset({
    required this.id,
    required this.label,
    required this.baseUrl,
    required this.model,
    this.needsKey = true,
    this.note,
  });

  final String id;
  final String label;
  final String baseUrl;
  final String model;

  /// 本地模型（Ollama / LM Studio）不需要 key。
  final bool needsKey;
  final String? note;
}

const List<AiPreset> kAiPresets = <AiPreset>[
  AiPreset(
    id: 'openai',
    label: 'OpenAI',
    baseUrl: 'https://api.openai.com/v1/chat/completions',
    model: 'gpt-4o-mini',
  ),
  AiPreset(
    id: 'deepseek',
    label: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com/v1/chat/completions',
    model: 'deepseek-chat',
  ),
  AiPreset(
    id: 'zhipu',
    label: '智谱 GLM',
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4/chat/completions',
    model: 'glm-4-flash',
  ),
  AiPreset(
    id: 'moonshot',
    label: 'Moonshot',
    baseUrl: 'https://api.moonshot.cn/v1/chat/completions',
    model: 'moonshot-v1-8k',
  ),
  AiPreset(
    id: 'qwen',
    label: '通义千问',
    baseUrl:
        'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
    model: 'qwen-turbo',
  ),
  AiPreset(
    id: 'ollama',
    label: '本地 Ollama',
    baseUrl: 'http://127.0.0.1:11434/v1/chat/completions',
    model: 'qwen2.5:7b',
    needsKey: false,
    note: '需先在本地 ollama pull 对应模型',
  ),
  AiPreset(
    id: 'custom',
    label: '自定义（任意 OpenAI 兼容端点）',
    baseUrl: '',
    model: '',
    needsKey: false,
  ),
];

AiPreset? presetById(String id) {
  for (final preset in kAiPresets) {
    if (preset.id == id) return preset;
  }
  return null;
}

/// 根据 baseUrl 猜一个预设，用来在设置页回显当前选的是哪家。
AiPreset? presetForBaseUrl(String baseUrl) {
  final normalized = baseUrl.trim().toLowerCase();
  if (normalized.isEmpty) return null;
  for (final preset in kAiPresets) {
    if (preset.baseUrl.isEmpty) continue;
    if (normalized == preset.baseUrl.toLowerCase()) return preset;
  }
  return null;
}
