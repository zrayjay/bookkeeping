import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/ledger/undo_import_batch.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;
  late FixedClock clock;

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    clock = FixedClock(DateTime(2026, 12, 23, 10));
  });

  Future<String> importOne({String merchant = '面馆'}) async {
    final table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', merchant],
    ]);
    final preview = await PreviewLedgerImport(repo, clock).call(fileName: '$merchant.csv', table: table);
    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    return committed.requireValue.batchId!;
  }

  test('undo import deletes only that batch', () async {
    final first = await importOne(merchant: '面馆');
    clock = FixedClock(DateTime(2026, 12, 23, 11));
    final second = await importOne(merchant: '便利店');
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '9.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '手工账',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );

    final undone = await UndoImportBatch(repo, clock).call(UndoImportBatchCommand(batchId: first));
    expect(undone.requireValue.deleted, hasLength(1));
    final remaining = await repo.listTransactions();
    expect(remaining.map((item) => item.merchant).toSet(), {'便利店', '手工账'});
    expect((await repo.findImportBatch(first))!.undone, isTrue);
    expect((await repo.findImportBatch(second))!.undone, isFalse);
  });

  test('modified imported bills stay unless includeModified is set', () async {
    final batchId = await importOne();
    final imported = (await repo.listTransactions()).single;
    clock = FixedClock(DateTime(2026, 12, 24, 9));
    await UpdateTransaction(repo, clock).call(
      UpdateTransactionCommand(
        id: imported.id,
        type: imported.type,
        amountYuan: '16.00',
        accountId: imported.accountId,
        categoryId: imported.categoryId,
        merchant: imported.merchant,
        note: '改过备注',
        occurredAt: imported.occurredAt,
      ),
    );

    final kept = await UndoImportBatch(repo, clock).call(UndoImportBatchCommand(batchId: batchId));
    expect(kept.isFailure, isTrue);
    expect(kept.failure.message, '这批账单都已修改，请勾选后再撤销');
    expect(await repo.listTransactions(), hasLength(1));

    final removed = await UndoImportBatch(repo, clock).call(
      UndoImportBatchCommand(batchId: batchId, includeModified: true),
    );
    expect(removed.requireValue.deleted, hasLength(1));
    expect(await repo.listTransactions(), isEmpty);
  });
}
