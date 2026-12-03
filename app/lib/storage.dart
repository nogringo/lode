import 'dart:convert';
import 'dart:io';

/// A JSON document kept in a file, replaced whole on each write.
class JsonFile {
  JsonFile(this.file);

  final File file;
  Future<void> _writing = Future.value();

  /// Null when the file is missing or unreadable. Waits for the writes
  /// already asked for.
  Future<Object?> read() async {
    await _writing.then((_) {}, onError: (_) {});
    try {
      return jsonDecode(await file.readAsString());
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Writes land in order, each one whole: a crash midway leaves the previous
  /// document.
  Future<void> write(Object? json) {
    final text = jsonEncode(json);
    Future<void> replace() async {
      final temporary = File('${file.path}.tmp');
      await temporary.parent.create(recursive: true);
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(file.path);
    }

    return _writing = _writing.then(
      (_) => replace(),
      onError: (_) => replace(),
    );
  }
}
