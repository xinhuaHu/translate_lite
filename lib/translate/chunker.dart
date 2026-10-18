/// 输入 > maxChars 时先分块，逐块翻译后合并。
class TextChunker {
  const TextChunker({this.maxChars = 3000, this.minChars = 400});

  /// 单块字符上限，默认 3000。
  final int maxChars;

  /// 优先凑满的软下限，避免切出大量碎块。
  final int minChars;

  static const Set<String> _boundaries = <String>{
    '\n',
    '。',
    '！',
    '？',
    '；',
    '，',
    '.',
    '!',
    '?',
    ';',
    ',',
  };

  bool needsChunking(String text) => text.length > maxChars;

  List<String> split(String text) {
    if (!needsChunking(text)) return <String>[text];

    final chunks = <String>[];
    final buffer = StringBuffer();

    void flush() {
      if (buffer.isNotEmpty) {
        chunks.add(buffer.toString());
        buffer.clear();
      }
    }

    for (final segment in _segments(text)) {
      if (buffer.length + segment.length > maxChars &&
          buffer.length >= minChars) {
        flush();
      }
      if (segment.length > maxChars) {
        // 单段超长（无标点的长串）硬切
        for (var i = 0; i < segment.length; i += maxChars) {
          final end = (i + maxChars < segment.length)
              ? i + maxChars
              : segment.length;
          chunks.add(segment.substring(i, end));
        }
        continue;
      }
      buffer.write(segment);
    }
    flush();
    return chunks;
  }

  /// 合并译文：前一块以空白结尾则直接拼接，否则补一个空格。
  String merge(List<String> parts) {
    final buffer = StringBuffer();
    for (final part in parts) {
      if (buffer.isEmpty) {
        buffer.write(part);
        continue;
      }
      final previous = buffer.toString();
      final lastChar = previous.isEmpty ? '' : previous[previous.length - 1];
      if (lastChar == '\n' || lastChar == ' ') {
        buffer.write(part);
      } else {
        buffer
          ..write(' ')
          ..write(part);
      }
    }
    return buffer.toString();
  }

  /// 按标点边界切段，保留分隔符，避免切断句子。
  Iterable<String> _segments(String text) sync* {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(char);
      if (_boundaries.contains(char)) {
        yield buffer.toString();
        buffer.clear();
      }
    }
    if (buffer.isNotEmpty) yield buffer.toString();
  }
}
