import '../../core/logging/log_entry.dart';
import '../../core/logging/log_level.dart';

abstract class AppLogStore {
  Future<void> append(LogEntry entry);
  Future<List<LogEntry>> read({LogLevel? level});
  Future<void> clear();
  Future<String> exportText();
}
