import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/logging/log_entry.dart';
import '../../core/logging/log_level.dart';
import '../../core/logging/log_limits.dart';
import '../../domain/logging/app_log_store.dart';

class FileAppLogStore implements AppLogStore {
  FileAppLogStore({
    this.directory,
    this.maxBytes = LogLimits.maxFileBytes,
    this.maxLines = LogLimits.maxLines,
    this.maxLineBytes = LogLimits.maxLineBytes,
  });

  final Directory? directory;
  final int maxBytes;
  final int maxLines;
  final int maxLineBytes;
  Future<void> _queue = Future.value();

  Future<File> _file() async {
    final root = directory ?? await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(root.path, 'logs'));
    if (!folder.existsSync()) {
      folder.createSync(recursive: true);
    }
    return File(p.join(folder.path, 'app.log'));
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  @override
  Future<void> append(LogEntry entry) {
    return _enqueue(() async {
      final file = await _file();
      var clipped = clipLogEntry(entry);
      var line = jsonEncode(clipped.toJson());
      while (utf8.encode(line).length > maxLineBytes && (clipped.detail?.isNotEmpty ?? false)) {
        final nextDetail = clipLogText(clipped.detail!, (clipped.detail!.length / 2).floor());
        clipped = LogEntry(
          time: clipped.time,
          level: clipped.level,
          tag: clipped.tag,
          message: clipped.message,
          detail: nextDetail == clipped.detail ? null : nextDetail,
        );
        line = jsonEncode(clipped.toJson());
      }
      if (utf8.encode(line).length > maxLineBytes) {
        clipped = LogEntry(
          time: clipped.time,
          level: clipped.level,
          tag: clipped.tag,
          message: clipLogText(clipped.message, 80),
        );
        line = jsonEncode(clipped.toJson());
      }
      await file.writeAsString('$line\n', mode: FileMode.append, flush: true);
      await _trim(file);
    });
  }

  @override
  Future<List<LogEntry>> read({LogLevel? level}) {
    return _enqueue(() async {
      final file = await _file();
      await _trim(file);
      final entries = await _readAll(file);
      final filtered = level == null ? entries : entries.where((item) => item.level == level).toList();
      return filtered.reversed.toList();
    });
  }

  @override
  Future<void> clear() {
    return _enqueue(() async {
      final file = await _file();
      if (file.existsSync()) {
        await file.writeAsString('', flush: true);
      }
    });
  }

  @override
  Future<String> exportText() {
    return _enqueue(() async {
      final file = await _file();
      await _trim(file);
      final entries = await _readAll(file);
      return entries.map((item) => item.toLine()).join('\n');
    });
  }

  Future<List<LogEntry>> _readAll(File file) async {
    if (!file.existsSync()) {
      return const [];
    }
    final lines = await file.readAsLines();
    final entries = <LogEntry>[];
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      if (utf8.encode(line).length > maxLineBytes) continue;
      try {
        final decoded = jsonDecode(line);
        if (decoded is Map<String, dynamic>) {
          entries.add(clipLogEntry(LogEntry.fromJson(decoded)));
        }
      } catch (_) {
        entries.add(
          LogEntry(
            time: DateTime.now(),
            level: LogLevel.warn,
            tag: 'log',
            message: '无法解析一条日志',
            detail: clipLogText(line, LogLimits.maxDetailChars),
          ),
        );
      }
    }
    return entries;
  }

  Future<void> _trim(File file) async {
    if (!file.existsSync()) return;
    final lines = (await file.readAsLines())
        .where((line) => line.trim().isNotEmpty && utf8.encode(line).length <= maxLineBytes)
        .toList();
    var kept = lines.length > maxLines ? lines.sublist(lines.length - maxLines) : List<String>.of(lines);
    var encoded = kept.isEmpty ? '' : '${kept.join('\n')}\n';
    while (kept.isNotEmpty && utf8.encode(encoded).length > maxBytes) {
      kept.removeAt(0);
      encoded = kept.isEmpty ? '' : '${kept.join('\n')}\n';
    }
    final original = await file.readAsString();
    if (encoded == original) {
      return;
    }
    await file.writeAsString(encoded, flush: true);
  }
}
