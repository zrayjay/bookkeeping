import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/import_batch.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('imports ready rows and skips duplicates on second preview', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    expect(preview.requireValue.readyCount, 1);

    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.requireValue.imported, 1);
    expect(committed.requireValue.batchId, isNotNull);
    final saved = await repo.listTransactions();
    expect(saved, hasLength(1));
    expect(saved.first.source, EntrySource.importFile);
    expect(saved.first.merchant, '面馆');
    expect(saved.first.importBatchId, committed.requireValue.batchId);
    expect(await repo.listImportBatches(), hasLength(1));

    final again = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    expect(again.requireValue.readyCount, 0);
    expect(again.requireValue.skippedCount, 1);
  });

  test('imports two identical same-day rows and skips both on reimport', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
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

  test('does not collapse official rows that use slash as order id', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 24, 10));
    const table = SpreadsheetTable([
      ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态', '交易单号'],
      ['2026-12-21 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功', '/'],
      ['2026-12-21 13:00:00', '商户消费', '便利店', '水', '支出', '3.00', '零钱', '支付成功', '/'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'wechat.csv', table: table);
    expect(preview.requireValue.readyCount, 2);
  });

  test('creates missing WeChat categories on import commit', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 24, 10));
    const table = SpreadsheetTable([
      ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
      ['2026-12-21 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功'],
      ['2026-12-21 13:00:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功'],
      ['2026-12-21 14:00:00', '微信红包', '张三', '/', '收入', '6.66', '零钱', '已存入零钱'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'wechat.csv', table: table);
    expect(preview.requireValue.readyCount, 3);
    expect(preview.requireValue.rows[0].entry!.categoryId, 'food');
    expect(preview.requireValue.rows[1].message, '将新增分类「商户消费」');
    expect(preview.requireValue.rows[2].message, '将新增分类「微信红包」');
    expect((await repo.listCategories()).any((item) => item.name == '商户消费'), isFalse);

    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.requireValue.imported, 3);

    final categories = await repo.listCategories();
    final merchantSpend = categories.where((item) => item.name == '商户消费' && item.type == TransactionType.expense);
    final redPacket = categories.where((item) => item.name == '微信红包' && item.type == TransactionType.income);
    expect(merchantSpend, hasLength(1));
    expect(redPacket, hasLength(1));

    final saved = await repo.listTransactions();
    expect(saved.where((item) => item.merchant == '瑞幸咖啡').single.categoryId, 'food');
    expect(saved.where((item) => item.merchant == '街角小店').single.categoryId, merchantSpend.single.id);
    expect(saved.where((item) => item.merchant == '张三').single.categoryId, redPacket.single.id);
  });

  test('creates missing import categories and reuses existing ones', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 24, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
      ['2026-12-21', '支出', '88.00', '保险', '微信', '平安保险'],
      ['2026-12-22', '支出', '29.79', '保险', '支付宝', '平安保险'],
      ['2026-12-22', '收入', '55.00', '转账红包', '支付宝', '小蚕'],
      ['2026-12-22', '支出', '9.00', '', '微信', '便利店'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    expect(preview.requireValue.readyCount, 5);
    expect(preview.requireValue.rows[0].entry!.categoryId, 'food');
    expect(preview.requireValue.rows[0].entry!.createCategoryName, isNull);
    expect(preview.requireValue.rows[1].message, '将新增分类「保险」');
    expect(preview.requireValue.rows[3].message, '将新增分类「转账红包」');
    expect((await repo.listCategories()).any((item) => item.name == '保险'), isFalse);

    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.requireValue.imported, 5);

    final categories = await repo.listCategories();
    final insurance = categories.where((item) => item.name == '保险' && item.type == TransactionType.expense);
    final redPacket = categories.where((item) => item.name == '转账红包' && item.type == TransactionType.income);
    expect(insurance, hasLength(1));
    expect(redPacket, hasLength(1));

    final saved = await repo.listTransactions();
    expect(saved.where((item) => item.merchant == '面馆').single.categoryId, 'food');
    expect(saved.where((item) => item.amount.fen == 8800).single.categoryId, insurance.single.id);
    expect(saved.where((item) => item.amount.fen == 2979).single.categoryId, insurance.single.id);
    expect(saved.where((item) => item.merchant == '小蚕').single.categoryId, redPacket.single.id);
    expect(saved.where((item) => item.merchant == '便利店').single.categoryId, 'other');
    expect(await repo.findRememberedCategory('平安保险'), insurance.single.id);
  });

  test('reuses a category created after preview instead of adding it again', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 24, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '88.00', '保险', '微信', '平安保险'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    await repo.saveCategory(
      const Category(
        id: 'custom_insurance',
        name: '保险',
        type: TransactionType.expense,
        sortOrder: 20,
        iconKey: 'insurance',
      ),
    );

    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.requireValue.imported, 1);
    expect((await repo.listCategories()).where((item) => item.name == '保险'), hasLength(1));
    expect((await repo.listTransactions()).single.categoryId, 'custom_insurance');
  });

  test('rejects import categories longer than 8 characters', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 24, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '一二三四五六七八九', '微信', '面馆'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(
      fileName: 'a.csv',
      table: table,
    );
    expect(preview.requireValue.readyCount, 0);
    expect(preview.requireValue.rows.single.status, ImportRowStatus.error);
    expect(preview.requireValue.rows.single.message, '分类名称最多 8 个字');
    expect(
      (await repo.listCategories()).any((item) => item.name == '一二三四五六七八九'),
      isFalse,
    );
  });

  test('failed import commit leaves no batch, bills or new categories', () async {
    final repo = _FailCommitRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 24, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '88.00', '保险', '微信', '平安保险'],
    ]);

    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.isFailure, isTrue);
    expect(await repo.listTransactions(), isEmpty);
    expect(await repo.listImportBatches(), isEmpty);
    expect((await repo.listCategories()).any((item) => item.name == '保险'), isFalse);
  });
}

class _FailCommitRepository extends InMemoryLedgerRepository {
  @override
  Future<void> commitImportedBatch({
    required ImportBatch batch,
    required List<LedgerTransaction> transactions,
    List<Category> createdCategories = const [],
  }) async {
    throw Exception('disk');
  }
}
