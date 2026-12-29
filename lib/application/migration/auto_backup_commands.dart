import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/migration/auto_backup.dart';
import 'migration_commands.dart';

class SaveAutoBackupSettings {
  SaveAutoBackupSettings(this._store);

  final AutoBackupStore _store;

  Future<Result<AutoBackupSettings>> call({
    required bool enabled,
    required int intervalDays,
  }) async {
    if (intervalDays < 1 || intervalDays > 30) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '备份间隔需要在 1 到 30 天之间'));
    }
    final current = await _store.load();
    final next = current.copyWith(enabled: enabled, intervalDays: intervalDays);
    await _store.save(next);
    return Success(next);
  }
}

class RunAutoBackup {
  RunAutoBackup({
    required ExportLedgerBackup exporter,
    required AutoBackupStore store,
    required LocalBackupArchive archive,
    required Clock clock,
  })  : _exporter = exporter,
        _store = store,
        _archive = archive,
        _clock = clock;

  final ExportLedgerBackup _exporter;
  final AutoBackupStore _store;
  final LocalBackupArchive _archive;
  final Clock _clock;

  Future<Result<LocalBackupFile>> call({bool force = false}) async {
    try {
      final settings = await _store.load();
      final now = _clock.now();
      if (!force && !settings.overdue(now)) {
        return const Failure(AppFailure(FailureCode.invalidEntry, '还没到自动备份时间'));
      }
      final exported = await _exporter.call();
      if (exported is Failure<List<int>>) {
        return Failure(exported.failure);
      }
      final file = await _archive.write(
        fileName: _exporter.fileName(now),
        bytes: exported.requireValue,
        createdAt: now,
      );
      await _archive.prune(keepCount: settings.keepCount);
      await _store.save(settings.copyWith(lastBackupAt: now));
      await AppLog.info('backup', '已完成本地备份 ${file.fileName}');
      return Success(file);
    } catch (error, stack) {
      await AppLog.error('backup', '自动备份失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '自动备份失败'));
    }
  }
}

class MarkManualBackup {
  MarkManualBackup(this._store, this._clock);

  final AutoBackupStore _store;
  final Clock _clock;

  Future<void> call() async {
    final settings = await _store.load();
    await _store.save(settings.copyWith(lastBackupAt: _clock.now()));
  }
}
