import 'package:bookkeeping/application/ledger/category_commands.dart';
import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/application/ledger/undo_import_batch.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/import_batch.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;
  late FixedClock clock;

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    clock = FixedClock(DateTime(2026, 12, 24, 10));
  });

  Future<ImportPreview> previewOf(SpreadsheetTable table, {String fileName = 'bill.csv'}) async {
    return (await PreviewLedgerImport(repo, clock).call(fileName: fileName, table: table)).requireValue;
  }

  test('preview does not persist new categories until commit', () async {
    final preview = await previewOf(
      const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-21 13:00:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功'],
      ]),
      fileName: 'wechat.csv',
    );

    expect(preview.rows.single.message, '将新增分类「商户消费」');
    expect((await repo.listCategories()).any((item) => item.name == '商户消费'), isFalse);
    expect(await repo.listTransactions(), isEmpty);
  });

  test('commit creates each missing WeChat category once and remembers the merchant', () async {
    final preview = await previewOf(
      const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-21 13:00:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功'],
        ['2026-12-21 13:10:00', '商户消费', '巷口小铺', '收款', '支出', '7.00', '零钱', '支付成功'],
        ['2026-12-21 14:00:00', '微信红包', '张三', '/', '收入', '6.66', '零钱', '已存入零钱'],
        ['2026-12-21 15:00:00', '微信红包', '李四', '/', '收入', '1.00', '零钱', '已存入零钱'],
      ]),
      fileName: 'wechat.csv',
    );

    final committed = await CommitLedgerImport(repo, clock).call(preview);
    expect(committed.requireValue.imported, 4);

    final categories = await repo.listCategories();
    expect(categories.where((item) => item.name == '商户消费' && item.type == TransactionType.expense), hasLength(1));
    expect(categories.where((item) => item.name == '微信红包' && item.type == TransactionType.income), hasLength(1));

    final merchantSpend = categories.firstWhere((item) => item.name == '商户消费');
    final redPacket = categories.firstWhere((item) => item.name == '微信红包');
    final saved = await repo.listTransactions();
    expect(saved.where((item) => item.merchant == '街角小店').single.categoryId, merchantSpend.id);
    expect(saved.where((item) => item.merchant == '巷口小铺').single.categoryId, merchantSpend.id);
    expect(saved.where((item) => item.merchant == '张三').single.categoryId, redPacket.id);
    expect(await repo.findRememberedCategory('街角小店'), merchantSpend.id);
  });

  test('reimport reuses categories created by the previous WeChat batch', () async {
    const first = SpreadsheetTable([
      ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态', '交易单号'],
      ['2026-12-21 13:00:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功', 'wx-1'],
    ]);
    const second = SpreadsheetTable([
      ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态', '交易单号'],
      ['2026-12-22 13:00:00', '商户消费', '巷口小铺', '收款', '支出', '7.00', '零钱', '支付成功', 'wx-2'],
    ]);

    final firstPreview = await previewOf(first, fileName: 'wechat.csv');
    await CommitLedgerImport(repo, clock).call(firstPreview);
    final created = (await repo.listCategories()).firstWhere((item) => item.name == '商户消费');

    final secondPreview = await previewOf(second, fileName: 'wechat.csv');
    expect(secondPreview.rows.single.entry!.categoryId, created.id);
    expect(secondPreview.rows.single.entry!.createCategoryName, isNull);
    expect(secondPreview.rows.single.message, '可导入');

    await CommitLedgerImport(repo, clock).call(secondPreview);
    expect((await repo.listCategories()).where((item) => item.name == '商户消费'), hasLength(1));
  });

  test('commit reuses a category created after preview instead of adding it again', () async {
    final preview = await previewOf(
      const SpreadsheetTable([
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 13:00:00', '保险', '平安保险', '产险保费', '支出', '88.00', '余额', '交易成功'],
      ]),
      fileName: 'alipay.csv',
    );
    expect(preview.rows.single.message, '将新增分类「保险」');

    await repo.saveCategory(
      const Category(
        id: 'custom_insurance',
        name: '保险',
        type: TransactionType.expense,
        sortOrder: 20,
        iconKey: 'insurance',
      ),
    );

    final committed = await CommitLedgerImport(repo, clock).call(preview);
    expect(committed.requireValue.imported, 1);
    expect((await repo.listCategories()).where((item) => item.name == '保险'), hasLength(1));
    expect((await repo.listTransactions()).single.categoryId, 'custom_insurance');
  });

  test('same custom name can exist once for expense and once for income', () async {
    final preview = await previewOf(
      const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '支付方式', '商户'],
        ['2026-12-21', '支出', '20.00', '红包', '微信', '发出'],
        ['2026-12-21', '收入', '8.00', '红包', '微信', '收到'],
      ]),
    );

    await CommitLedgerImport(repo, clock).call(preview);
    final categories = await repo.listCategories();
    expect(categories.where((item) => item.name == '红包' && item.type == TransactionType.expense), hasLength(1));
    expect(categories.where((item) => item.name == '红包' && item.type == TransactionType.income), hasLength(1));
    final saved = await repo.listTransactions();
    expect(
      saved.firstWhere((item) => item.merchant == '发出').categoryId,
      categories.firstWhere((item) => item.name == '红包' && item.type == TransactionType.expense).id,
    );
    expect(
      saved.firstWhere((item) => item.merchant == '收到').categoryId,
      categories.firstWhere((item) => item.name == '红包' && item.type == TransactionType.income).id,
    );
  });

  test('undo removes imported bills but keeps categories created by that import', () async {
    final preview = await previewOf(
      const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-21 13:00:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功'],
      ]),
      fileName: 'wechat.csv',
    );
    final committed = await CommitLedgerImport(repo, clock).call(preview);
    expect((await repo.listCategories()).any((item) => item.name == '商户消费'), isTrue);

    final undone = await UndoImportBatch(repo, clock).call(
      UndoImportBatchCommand(batchId: committed.requireValue.batchId!),
    );
    expect(undone.requireValue.deleted, hasLength(1));
    expect(await repo.listTransactions(), isEmpty);
    expect((await repo.listCategories()).any((item) => item.name == '商户消费'), isTrue);
  });

  test('failed commit leaves no new WeChat categories or bills', () async {
    final failing = _FailCommitRepository();
    await failing.ensureSeeded();
    final preview = (await PreviewLedgerImport(failing, clock).call(
      fileName: 'wechat.csv',
      table: const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-21 13:00:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功'],
      ]),
    ))
        .requireValue;

    final committed = await CommitLedgerImport(failing, clock).call(preview);
    expect(committed.isFailure, isTrue);
    expect(await failing.listTransactions(), isEmpty);
    expect(await failing.listImportBatches(), isEmpty);
    expect((await failing.listCategories()).any((item) => item.name == '商户消费'), isFalse);
  });

  test('WeChat import still works after deleting 其他', () async {
    await DeleteCategory(repo).call('other');
    final preview = await previewOf(
      const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-21 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功'],
        ['2026-12-21 13:00:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功'],
        ['2026-12-21 17:00:00', '零钱充值', '浦发银行', '/', '/', '100.00', '浦发银行储蓄卡(5931)', '充值完成'],
      ]),
      fileName: 'wechat.csv',
    );

    expect(preview.readyCount, 3);
    final committed = await CommitLedgerImport(repo, clock).call(preview);
    expect(committed.requireValue.imported, 3);
    final ids = (await repo.listCategories()).map((item) => item.id).toSet();
    for (final tx in await repo.listTransactions()) {
      expect(ids.contains(tx.categoryId), isTrue);
    }
    expect((await repo.listCategories()).any((item) => item.name == '商户消费'), isTrue);
    expect((await repo.listCategories()).any((item) => item.name == '零钱充值'), isFalse);
  });

  test('Alipay transfer commit does not create 投资理财 and refunds reuse 退款', () async {
    final preview = await previewOf(
      const SpreadsheetTable([
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-19 10:00:00', '投资理财', '网商银行', '余额宝-转出到银行卡', '不计收支', '100.00', '中国工商银行储蓄卡(2097)', '交易成功'],
        ['2026-12-21 17:00:00', '退款', '迅充电', '退款-迅充电', '不计收支', '14.51', '余额', '退款成功'],
        ['2026-12-21 18:00:00', '退款', '小桔充电', '退款-小桔充电预付', '不计收支', '8.00', '余额', '退款成功'],
      ]),
      fileName: 'alipay.csv',
    );

    expect(preview.rows[0].entry!.type, TransactionType.transfer);
    expect(preview.rows[0].entry!.createCategoryName, isNull);
    expect(preview.rows[1].message, '将新增分类「退款」');

    final committed = await CommitLedgerImport(repo, clock).call(preview);
    expect(committed.requireValue.imported, 3);
    expect((await repo.listCategories()).any((item) => item.name == '投资理财'), isFalse);
    expect((await repo.listCategories()).where((item) => item.name == '退款'), hasLength(1));

    final refundCategory = (await repo.listCategories()).firstWhere((item) => item.name == '退款');
    final saved = await repo.listTransactions();
    expect(saved.where((item) => item.type == TransactionType.transfer).single.categoryId, 'other');
    expect(saved.where((item) => item.type == TransactionType.refund).every((item) => item.categoryId == refundCategory.id), isTrue);

    final again = await previewOf(
      const SpreadsheetTable([
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态', '交易订单号'],
        ['2026-12-22 17:00:00', '退款', '迅充电', '退款-迅充电', '不计收支', '3.00', '余额', '退款成功', 'ali-refund-2'],
      ]),
      fileName: 'alipay.csv',
    );
    expect(again.rows.single.entry!.categoryId, refundCategory.id);
    expect(again.rows.single.entry!.createCategoryName, isNull);
  });

  test('template blank category stays 其他 after commit and does not invent a merchant category', () async {
    final preview = await previewOf(
      const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '支付方式', '商户'],
        ['2026-12-21', '支出', '16.00', '', '微信', '便利店'],
        ['2026-12-21', '支出', '18.00', '保险', '微信', '平安保险'],
      ]),
    );
    await CommitLedgerImport(repo, clock).call(preview);
    final saved = await repo.listTransactions();
    expect(saved.firstWhere((item) => item.merchant == '便利店').categoryId, 'other');
    expect((await repo.listCategories()).any((item) => item.name == '便利店'), isFalse);
    expect((await repo.listCategories()).any((item) => item.name == '保险'), isTrue);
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
