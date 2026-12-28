import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/ledger/entities/import_batch.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/import_undo_policy.dart';

class UndoImportBatchCommand {
  const UndoImportBatchCommand({
    required this.batchId,
    this.includeModified = false,
  });

  final String batchId;
  final bool includeModified;
}

class UndoImportBatchResult {
  const UndoImportBatchResult({
    required this.deleted,
    required this.keptModified,
  });

  final List<LedgerTransaction> deleted;
  final int keptModified;
}

class ListImportBatchSnapshots {
  ListImportBatchSnapshots(
    this._repository, {
    ImportUndoPolicy? policy,
  }) : _policy = policy ?? const ImportUndoPolicy();

  final LedgerRepository _repository;
  final ImportUndoPolicy _policy;

  Future<List<ImportBatchSnapshot>> call() async {
    await _repository.ensureSeeded();
    final batches = await _repository.listImportBatches();
    final snapshots = <ImportBatchSnapshot>[];
    for (final batch in batches) {
      final remaining = await _repository.listTransactionsByImportBatch(batch.id);
      snapshots.add(_policy.snapshot(batch: batch, remaining: remaining));
    }
    return snapshots;
  }
}

class GetImportBatchSnapshot {
  GetImportBatchSnapshot(
    this._repository, {
    ImportUndoPolicy? policy,
  }) : _policy = policy ?? const ImportUndoPolicy();

  final LedgerRepository _repository;
  final ImportUndoPolicy _policy;

  Future<ImportBatchSnapshot?> call(String batchId) async {
    final batch = await _repository.findImportBatch(batchId);
    if (batch == null) return null;
    final remaining = await _repository.listTransactionsByImportBatch(batch.id);
    return _policy.snapshot(batch: batch, remaining: remaining);
  }
}

class UndoImportBatch {
  UndoImportBatch(
    this._repository,
    this._clock, {
    ImportUndoPolicy? policy,
  }) : _policy = policy ?? const ImportUndoPolicy();

  final LedgerRepository _repository;
  final Clock _clock;
  final ImportUndoPolicy _policy;

  Future<Result<UndoImportBatchResult>> call(UndoImportBatchCommand command) async {
    try {
      final batch = await _repository.findImportBatch(command.batchId);
      if (batch == null) {
        return const Failure(AppFailure(FailureCode.notFound, '找不到这次导入'));
      }
      if (batch.undone) {
        return const Failure(AppFailure(FailureCode.invalidEntry, '这次导入已经撤销过了'));
      }
      final remaining = await _repository.listTransactionsByImportBatch(batch.id);
      if (remaining.isEmpty) {
        await _repository.applyImportUndo(
          batch: batch.copyWith(undoneAt: _clock.now()),
          deleteIds: const [],
          markUndone: true,
        );
        return const Success(UndoImportBatchResult(deleted: [], keptModified: 0));
      }
      final plan = _policy.plan(remaining);
      final targets = command.includeModified
          ? [...plan.unmodified, ...plan.modified]
          : plan.unmodified;
      if (targets.isEmpty) {
        return const Failure(AppFailure(FailureCode.invalidEntry, '这批账单都已修改，请勾选后再撤销'));
      }
      final leftoverCount = remaining.length - targets.length;
      await _repository.applyImportUndo(
        batch: batch.copyWith(undoneAt: _clock.now()),
        deleteIds: [for (final tx in targets) tx.id],
        markUndone: leftoverCount <= 0,
      );
      await AppLog.info('import', '撤销导入 ${batch.fileName}，删除 ${targets.length} 笔');
      return Success(
        UndoImportBatchResult(
          deleted: targets,
          keptModified: command.includeModified ? 0 : plan.modified.length,
        ),
      );
    } catch (error, stack) {
      await AppLog.error('import', '撤销导入失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '撤销失败，账本未改动'));
    }
  }
}
