/// 基于字符集的轻量语言识别。离线、零成本，够用来做「中英互译自动换向」。
///
/// 能力边界（不吹）：只分得出汉字 / 假名 / 谚文 / 西里尔 / 拉丁字母这几类书写系统。
/// 拉丁字母一律记成 en，法语、西班牙语会被当成英语，这是已知限制。
class LanguageGuess {
  const LanguageGuess(this.code, this.confidence);

  /// zh / ja / ko / ru / en / und（无法判断）
  final String code;

  /// 主导书写系统占全部字母类字符的比例，0~1
  final double confidence;

  bool get isConfident => code != 'und' && confidence >= 0.5;

  @override
  String toString() => '$code(${(confidence * 100).round()}%)';
}

LanguageGuess detectLanguage(String text) {
  var han = 0;
  var kana = 0;
  var hangul = 0;
  var latin = 0;
  var cyrillic = 0;

  for (final rune in text.runes) {
    if (_isKana(rune)) {
      kana++;
    } else if (_isHangul(rune)) {
      hangul++;
    } else if (_isHan(rune)) {
      han++;
    } else if (_isCyrillic(rune)) {
      cyrillic++;
    } else if (_isLatin(rune)) {
      latin++;
    }
  }

  final total = han + kana + hangul + latin + cyrillic;
  if (total == 0) return const LanguageGuess('und', 0);

  // 假名/谚文是决定性的，汉字本身区分不了中英日
  if (kana > 0) return LanguageGuess('ja', (kana + han) / total);
  if (hangul > 0) return LanguageGuess('ko', hangul / total);

  final ranked = <MapEntry<String, int>>[
    MapEntry<String, int>('zh', han),
    MapEntry<String, int>('ru', cyrillic),
    MapEntry<String, int>('en', latin),
  ]..sort((a, b) => b.value.compareTo(a.value));

  final top = ranked.first;
  if (top.value == 0) return const LanguageGuess('und', 0);
  return LanguageGuess(top.key, top.value / total);
}

String baseLanguage(String code) {
  final index = code.indexOf(RegExp(r'[-_]'));
  return (index == -1 ? code : code.substring(0, index)).toLowerCase();
}

/// 决定这次到底译成什么语言。
class RouteDecision {
  const RouteDecision({
    required this.from,
    required this.to,
    required this.guess,
    required this.switched,
  });

  /// 给 provider 的源语言，判断不出来就 auto，交给服务端。
  final String from;
  final String to;
  final LanguageGuess guess;

  /// 是否因为「源语言 == 目标语言」而自动换向
  final bool switched;

  @override
  String toString() => '$from->$to${switched ? '(换向)' : ''}';
}

class LanguageRouter {
  const LanguageRouter({
    required this.target,
    this.alternate = 'en',
    this.autoSwitch = true,
  });

  final String target;

  /// 命中目标语言时改用的语言，默认英语。
  final String alternate;
  final bool autoSwitch;

  /// [sourceLanguage] 传 'auto' 时按文本识别，否则以用户指定的源语言为准。
  RouteDecision resolve(String text, {String sourceLanguage = 'auto'}) {
    final guess = sourceLanguage == 'auto'
        ? detectLanguage(text)
        : LanguageGuess(sourceLanguage, 1);
    if (!autoSwitch || !guess.isConfident) {
      return RouteDecision(
        from: sourceLanguage != 'auto'
            ? sourceLanguage
            : (guess.isConfident ? guess.code : 'auto'),
        to: target,
        guess: guess,
        switched: false,
      );
    }

    final from = sourceLanguage != 'auto' ? sourceLanguage : guess.code;
    if (baseLanguage(guess.code) != baseLanguage(target)) {
      return RouteDecision(
        from: from,
        to: target,
        guess: guess,
        switched: false,
      );
    }

    // 源语言正好是目标语言：中↔英 互切，其他情况退到备用语言
    final flipped = baseLanguage(target) == 'zh' ? alternate : 'zh-CN';
    return RouteDecision(from: from, to: flipped, guess: guess, switched: true);
  }
}

bool _isHan(int rune) =>
    (rune >= 0x4E00 && rune <= 0x9FFF) ||
    (rune >= 0x3400 && rune <= 0x4DBF) ||
    (rune >= 0xF900 && rune <= 0xFAFF);

bool _isKana(int rune) =>
    (rune >= 0x3040 && rune <= 0x309F) || (rune >= 0x30A0 && rune <= 0x30FF);

bool _isHangul(int rune) =>
    (rune >= 0xAC00 && rune <= 0xD7AF) || (rune >= 0x1100 && rune <= 0x11FF);

bool _isCyrillic(int rune) => rune >= 0x0400 && rune <= 0x04FF;

bool _isLatin(int rune) =>
    (rune >= 0x41 && rune <= 0x5A) ||
    (rune >= 0x61 && rune <= 0x7A) ||
    (rune >= 0x00C0 && rune <= 0x024F);
