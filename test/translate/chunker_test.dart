import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/chunker.dart';

void main() {
  group('TextChunker', () {
    const chunker = TextChunker(maxChars: 100, minChars: 20);

    test('短文本不分块', () {
      expect(chunker.needsChunking('hello'), isFalse);
      expect(chunker.split('hello'), <String>['hello']);
    });

    test('长文本按标点切分且不丢内容', () {
      final text = '第一句。' * 60;
      final chunks = chunker.split(text);
      expect(chunks.length, greaterThan(1));
      for (final chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(100));
      }
      expect(chunks.join(), text);
    });

    test('无标点超长串硬切', () {
      final text = 'a' * 250;
      final chunks = chunker.split(text);
      expect(chunks.map((c) => c.length).reduce((a, b) => a + b), 250);
      expect(chunks.every((c) => c.length <= 100), isTrue);
    });

    test('合并译文补空格', () {
      expect(chunker.merge(<String>['Hello', 'world']), 'Hello world');
      expect(chunker.merge(<String>['line\n', 'next']), 'line\nnext');
    });
  });
}
