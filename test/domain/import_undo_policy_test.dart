import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/import_batch.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/services/import_undo_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const policy = ImportUndoPolicy();
  final created = DateTime(2026, 12, 21, 10);

  LedgerTransaction tx({required String id, DateTime? updatedAt}) {
    return LedgerTransaction(
      id: id,
      type: TransactionType.expense,
      amount: Money.fromFen(1600),
      occurredAt: created,
      accountId: 'wechat',
      categoryId: 'food',
      merchant: '面馆',
      note: '',
      source: EntrySource.importFile,
      fingerprint: id,
      createdAt: created,
      updatedAt: updatedAt ?? created,
      importBatchId: 'batch-1',
    );
  }

  test('updated after created is treated as modified', () {
    expect(policy.isModified(tx(id: '1')), isFalse);
    expect(policy.isModified(tx(id: '2', updatedAt: created.add(const Duration(minutes: 1)))), isTrue);
    expect(policy.isModified(tx(id: '3', updatedAt: created.add(const Duration(microseconds: 1)))), isTrue);
  });

  test('snapshot status reflects remaining and modified bills', () {
    final batch = ImportBatch(
      id: 'batch-1',
      sourceLabel: '模板账单',
      fileName: 'a.csv',
      importedCount: 2,
      skippedCount: 0,
      createdAt: created,
    );
    expect(
      policy.snapshot(batch: batch, remaining: [tx(id: '1'), tx(id: '2')]).status,
      ImportBatchStatus.undoable,
    );
    expect(
      policy
          .snapshot(
            batch: batch,
            remaining: [tx(id: '1'), tx(id: '2', updatedAt: created.add(const Duration(hours: 1)))],
          )
          .status,
      ImportBatchStatus.partiallyEdited,
    );
    expect(
      policy.snapshot(batch: batch, remaining: const []).status,
      ImportBatchStatus.undone,
    );
  });
}
