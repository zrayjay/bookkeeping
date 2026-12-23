import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('imports ready rows and skips duplicates on second preview', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '账户', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    expect(preview.requireValue.readyCount, 1);

    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.requireValue.imported, 1);
    final saved = await repo.listTransactions();
    expect(saved, hasLength(1));
    expect(saved.first.source, EntrySource.importFile);
    expect(saved.first.merchant, '面馆');

    final again = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    expect(again.requireValue.readyCount, 0);
    expect(again.requireValue.skippedCount, 1);
  });

  test('imports two identical same-day rows and skips both on reimport', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '账户', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    expect(preview.requireValue.readyCount, 2);
    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.requireValue.imported, 2);
    expect(await repo.listTransactions(), hasLength(2));

    final again = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    expect(again.requireValue.readyCount, 0);
    expect(again.requireValue.skippedCount, 2);
  });
}
