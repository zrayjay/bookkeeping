import '../../core/time/local_time.dart';

class AutoBackupSettings {
  const AutoBackupSettings({
    this.enabled = false,
    this.intervalDays = 7,
    this.lastBackupAt,
    this.keepCount = 5,
  });

  final bool enabled;
  final int intervalDays;
  final DateTime? lastBackupAt;
  final int keepCount;

  AutoBackupSettings copyWith({
    bool? enabled,
    int? intervalDays,
    Object? lastBackupAt = _unset,
    int? keepCount,
  }) {
    return AutoBackupSettings(
      enabled: enabled ?? this.enabled,
      intervalDays: intervalDays ?? this.intervalDays,
      lastBackupAt: identical(lastBackupAt, _unset) ? this.lastBackupAt : lastBackupAt as DateTime?,
      keepCount: keepCount ?? this.keepCount,
    );
  }

  bool overdue(DateTime now) {
    if (!enabled) return false;
    final last = lastBackupAt;
    if (last == null) return true;
    final lastDay = asLocalTime(last);
    final today = asLocalTime(now);
    return DateTime(today.year, today.month, today.day)
            .difference(DateTime(lastDay.year, lastDay.month, lastDay.day))
            .inDays >=
        intervalDays;
  }
}

class LocalBackupFile {
  const LocalBackupFile({
    required this.path,
    required this.fileName,
    required this.createdAt,
    required this.bytes,
  });

  final String path;
  final String fileName;
  final DateTime createdAt;
  final int bytes;
}

abstract class AutoBackupStore {
  Future<AutoBackupSettings> load();
  Future<void> save(AutoBackupSettings settings);
}

abstract class LocalBackupArchive {
  Future<LocalBackupFile> write({
    required String fileName,
    required List<int> bytes,
    required DateTime createdAt,
  });
  Future<List<LocalBackupFile>> list();
  Future<List<int>> read(String path);
  Future<void> prune({required int keepCount});
}

const Object _unset = Object();
