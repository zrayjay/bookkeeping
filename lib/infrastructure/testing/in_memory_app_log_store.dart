import '../../core/logging/bounded_log_buffer.dart';
import '../../core/logging/log_entry.dart';
import '../../core/logging/log_level.dart';
import '../../core/logging/log_limits.dart';
import '../../domain/logging/app_log_store.dart';

class InMemoryAppLogStore implements AppLogStore {
  InMemoryAppLogStore({
    int maxLines = LogLimits.maxLines,
    int maxBytes = LogLimits.maxMemoryBytes,
  }) : _buffer = BoundedLogBuffer(maxLines: maxLines, maxBytes: maxBytes);

  final BoundedLogBuffer _buffer;

  int get length => _buffer.length;
  int get bytes => _buffer.bytes;

  @override
  Future<void> append(LogEntry entry) async {
    _buffer.add(entry);
  }

  @override
  Future<List<LogEntry>> read({LogLevel? level}) async {
    return _buffer.read(level: level);
  }

  @override
  Future<void> clear() async {
    _buffer.clear();
  }

  @override
  Future<String> exportText() async {
    return _buffer.exportText();
  }
}
