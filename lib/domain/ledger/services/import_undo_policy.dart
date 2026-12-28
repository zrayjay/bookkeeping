import '../entities/import_batch.dart';
import '../entities/ledger_transaction.dart';

class ImportUndoPlan {
  const ImportUndoPlan({
    required this.unmodified,
    required this.modified,
  });

  final List<LedgerTransaction> unmodified;
  final List<LedgerTransaction> modified;

  int get remainingCount => unmodified.length + modified.length;
}

class ImportUndoPolicy {
  const ImportUndoPolicy();

  bool isModified(LedgerTransaction tx) =>
      !tx.updatedAt.isAtSameMomentAs(tx.createdAt);

  ImportUndoPlan plan(List<LedgerTransaction> remaining) {
    final unmodified = <LedgerTransaction>[];
    final modified = <LedgerTransaction>[];
    for (final tx in remaining) {
      if (isModified(tx)) {
        modified.add(tx);
      } else {
        unmodified.add(tx);
      }
    }
    return ImportUndoPlan(unmodified: unmodified, modified: modified);
  }

  ImportBatchSnapshot snapshot({
    required ImportBatch batch,
    required List<LedgerTransaction> remaining,
  }) {
    final undoPlan = plan(remaining);
    return ImportBatchSnapshot(
      batch: batch,
      remainingCount: undoPlan.remainingCount,
      modifiedCount: undoPlan.modified.length,
    );
  }
}
