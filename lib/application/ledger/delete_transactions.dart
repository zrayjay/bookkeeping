import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';

class DeleteTransactionsResult {
  const DeleteTransactionsResult({
    required this.deleted,
    required this.skippedMissing,
  });

  final List<LedgerTransaction> deleted;
  final int skippedMissing;
}

class DeleteTransactions {
  DeleteTransactions(this._repository);

  final LedgerRepository _repository;

  Future<Result<DeleteTransactionsResult>> call(List<String> ids) async {
    if (ids.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '请先选择账单'));
    }
    try {
      final deleted = <LedgerTransaction>[];
      var skippedMissing = 0;
      final seen = <String>{};
      for (final id in ids) {
        if (!seen.add(id)) continue;
        final existing = await _repository.findTransaction(id);
        if (existing == null) {
          skippedMissing += 1;
          continue;
        }
        deleted.add(existing);
      }
      if (deleted.isEmpty) {
        return const Failure(AppFailure(FailureCode.notFound, '选中的账单已经不在了'));
      }
      await _repository.deleteTransactions([for (final tx in deleted) tx.id]);
      await AppLog.info('ledger', '批量删除账单 ${deleted.length} 笔');
      return Success(DeleteTransactionsResult(deleted: deleted, skippedMissing: skippedMissing));
    } catch (error, stack) {
      await AppLog.error('ledger', '批量删除失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '删除失败，账本未改动'));
    }
  }
}

class RestoreTransactions {
  RestoreTransactions(this._repository);

  final LedgerRepository _repository;

  Future<Result<int>> call(List<LedgerTransaction> snapshots) async {
    if (snapshots.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '没有可恢复的账单'));
    }
    try {
      for (final snapshot in snapshots) {
        final sameId = await _repository.findTransaction(snapshot.id);
        if (sameId != null) {
          return const Failure(AppFailure(FailureCode.storageFailed, '账单已存在，无法撤销'));
        }
        final sameFingerprint = await _repository.findByFingerprint(snapshot.fingerprint);
        if (sameFingerprint.any((item) => item.id != snapshot.id)) {
          return const Failure(AppFailure(FailureCode.duplicateSuspected, '账本里已有同一笔，无法撤销删除'));
        }
      }
      await _repository.saveTransactions(snapshots);
      await AppLog.info('ledger', '撤销删除 ${snapshots.length} 笔');
      return Success(snapshots.length);
    } catch (error, stack) {
      await AppLog.error('ledger', '撤销删除失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '撤销失败，账本未改动'));
    }
  }
}
