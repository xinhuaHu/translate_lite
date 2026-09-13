import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/app/host_log.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('ftl_log_'));
  tearDown(() => root.deleteSync(recursive: true));

  test('追加写，不覆盖历史', () {
    final log = HostLog(file: File('${root.path}/logs/app.log'));
    log.write('第一条');
    log.write('第二条');

    final lines = log.file.readAsLinesSync();
    expect(lines.length, 2);
    expect(lines.first, contains('第一条'));
    expect(lines.last, contains('第二条'));
  });

  test('超过上限时滚动一份，不会无限增长', () {
    final file = File('${root.path}/app.log');
    final log = HostLog(file: file, maxBytes: 32);
    log.write('x' * 64);
    log.write('触顶之后');

    expect(File('${file.path}.1').existsSync(), isTrue);
    expect(file.readAsStringSync(), contains('触顶之后'));
  });

  test('父目录不存在也能写', () {
    final log = HostLog(file: File('${root.path}/deep/nested/app.log'));
    log.write('hello');
    expect(log.file.existsSync(), isTrue);
  });
}
