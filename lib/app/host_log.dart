import 'dart:io';

/// 宿主日志：追加写，超过上限就滚动一份，写失败绝不影响主流程。
class HostLog {
  HostLog({File? file, this.maxBytes = 1024 * 1024})
    : file = file ?? defaultFile();

  final File file;
  final int maxBytes;

  static File defaultFile() {
    final home = Platform.environment['HOME'] ?? '.';
    return File(
      '$home/Library/Application Support/translate_lite/logs/app.log',
    );
  }

  void write(String message) {
    try {
      final line = '${DateTime.now().toIso8601String()} $message\n';
      if (file.existsSync() && file.lengthSync() > maxBytes) {
        file.copySync('${file.path}.1');
        file.writeAsStringSync(line);
        return;
      }
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(line, mode: FileMode.append);
    } on FileSystemException {
      // 日志不该把主流程拖下水
    }
  }
}
