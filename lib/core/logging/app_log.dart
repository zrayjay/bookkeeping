import '../../domain/logging/app_log_store.dart';
import 'bounded_log_buffer.dart';
import 'log_entry.dart';
import 'log_level.dart';
import 'log_limits.dart';
import 'log_redactor.dart';

class AppLog {
  AppLog._();

  static AppLogStore store = _MemoryLogStore();
  static final _listeners = <void Function()>{};

  static Future<void> init(AppLogStore next) async {
    store = next;
    await info('app', '应用启动');
  }

  static void addListener(void Function() listener) => _listeners.add(listener);

  static void removeListener(void Function() listener) => _listeners.remove(listener);

  static Future<void> info(String tag, String message, {String? detail}) {
    return _write(LogLevel.info, tag, message, detail: detail);
  }

  static Future<void> warn(String tag, String message, {String? detail}) {
    return _write(LogLevel.warn, tag, message, detail: detail);
  }

  static Future<void> error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? detail,
  }) {
    final parts = <String>[
      if (detail != null && detail.isNotEmpty) detail,
      if (error != null) error.toString(),
      if (stackTrace != null) stackTrace.toString(),
    ];
    return _write(
      LogLevel.error,
      tag,
      message,
      detail: parts.isEmpty ? null : parts.join('\n'),
    );
  }

  static Future<void> _write(
    LogLevel level,
    String tag,
    String message, {
    String? detail,
  }) async {
    final entry = clipLogEntry(
      LogEntry(
        time: DateTime.now(),
        level: level,
        tag: tag,
        message: redactLogText(message),
        detail: detail == null ? null : redactLogText(detail),
      ),
    );
    try {
      await store.append(entry);
      for (final listener in List.of(_listeners)) {
        listener();
      }
    } catch (_) {
      // Logging must never break the app.
    }
  }
}

class _MemoryLogStore implements AppLogStore {
  final BoundedLogBuffer _buffer = BoundedLogBuffer();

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
