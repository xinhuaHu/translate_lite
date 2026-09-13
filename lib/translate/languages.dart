/// 语言下拉里的一项。
class TranslateLanguage {
  const TranslateLanguage(this.code, this.label);

  final String code;
  final String label;
}

/// 源语言下拉里的特殊项：交给服务端/本地识别。
const TranslateLanguage kAutoDetect = TranslateLanguage('auto', '自动检测');

/// 目标语言下拉里的特殊项：按识别结果自动换向。
const TranslateLanguage kAutoTarget = TranslateLanguage('auto', '自动选择');

/// 常用语言表。够用即可，后续按需加。
const List<TranslateLanguage> kLanguages = <TranslateLanguage>[
  TranslateLanguage('zh-CN', '简体中文'),
  TranslateLanguage('zh-TW', '繁体中文'),
  TranslateLanguage('en', '英语'),
  TranslateLanguage('ja', '日语'),
  TranslateLanguage('ko', '韩语'),
  TranslateLanguage('fr', '法语'),
  TranslateLanguage('de', '德语'),
  TranslateLanguage('es', '西班牙语'),
  TranslateLanguage('ru', '俄语'),
  TranslateLanguage('pt', '葡萄牙语'),
  TranslateLanguage('it', '意大利语'),
  TranslateLanguage('ar', '阿拉伯语'),
  TranslateLanguage('th', '泰语'),
  TranslateLanguage('vi', '越南语'),
];

/// 地区码与基础码都转成中文名：zh-CN / zh_CN / zh 都能出「中文」。
String languageLabel(String code) {
  if (code == 'auto') return '自动';
  final normalized = code.trim().replaceAll('_', '-').toLowerCase();
  if (normalized.isEmpty) return code;
  for (final language in kLanguages) {
    if (language.code.toLowerCase() == normalized) return language.label;
  }
  final base = normalized.split('-').first;
  const baseNames = <String, String>{
    'zh': '中文',
    'en': '英语',
    'ja': '日语',
    'ko': '韩语',
    'ru': '俄语',
    'fr': '法语',
    'de': '德语',
    'es': '西班牙语',
    'pt': '葡萄牙语',
    'it': '意大利语',
    'ar': '阿拉伯语',
    'th': '泰语',
    'vi': '越南语',
    'und': '未知',
  };
  return baseNames[base] ?? code;
}
