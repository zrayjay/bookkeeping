import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_batch_commands.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/import_batch.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/entities/transaction_query.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_batch_summary.dart';
import 'package:bookkeeping/domain/ledger/services/transaction_query_matcher.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailingMemoryRepo extends InMemoryLedgerRepository {
  _FailingMemoryRepo({
    this.failRemember = false,
    this.failSaveBatch = false,
    this.failNthSaveTransaction,
  });

  bool failRemember;
  final bool failSaveBatch;
  final int? failNthSaveTransaction;
  var _saveTransactionCalls = 0;

  @override
  Future<void> rememberCategory(String merchant, String categoryId) async {
    if (failRemember) {
      throw StateError('remember failed');
    }
    return super.rememberCategory(merchant, categoryId);
  }

  @override
  Future<void> saveImportBatch(ImportBatch batch) async {
    if (failSaveBatch) {
      throw StateError('save batch failed');
    }
    return super.saveImportBatch(batch);
  }

  @override
  Future<void> saveTransaction(LedgerTransaction transaction) async {
    _saveTransactionCalls += 1;
    if (failNthSaveTransaction != null && _saveTransactionCalls == failNthSaveTransaction) {
      throw StateError('save transaction failed');
    }
    return super.saveTransaction(transaction);
  }
}

void main() {
  late InMemoryLedgerRepository repo;
  final clock = FixedClock(DateTime(2026, 12, 23, 10));
  const matcher = TransactionQueryMatcher();
  const categories = [
    Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
    Category(id: 'salary', name: '工资', type: TransactionType.income, sortOrder: 2),
  ];

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
  });

  Future<String> add({
    required TransactionType type,
    required String amount,
    required String categoryId,
    String merchant = '食堂',
    String accountId = 'cash',
    String? counterAccountId,
    DateTime? occurredAt,
  }) async {
    final created = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: type,
        amountYuan: amount,
        accountId: accountId,
        counterAccountId: counterAccountId,
        categoryId: categoryId,
        merchant: merchant,
        note: '',
        occurredAt: occurredAt ?? DateTime(2026, 12, 22, 12),
      ),
    );
    return created.requireValue.id;
  }

  LedgerTransaction tx({
    required String id,
    required int fen,
    TransactionType type = TransactionType.expense,
    String merchant = '食堂',
    String categoryId = 'food',
    DateTime? occurredAt,
  }) {
    final time = occurredAt ?? DateTime(2026, 12, 20, 12);
    return LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: time,
      accountId: 'cash',
      categoryId: categoryId,
      merchant: merchant,
      note: '',
      source: EntrySource.manual,
      fingerprint: id,
      createdAt: time,
      updatedAt: time,
    );
  }

  test('amount keyword 2 does not match 12.00 by substring', () {
    final result = matcher.apply(
      transactions: [
        tx(id: '1', fen: 1200),
        tx(id: '2', fen: 200),
        tx(id: '3', fen: 250),
      ],
      categories: categories,
      query: const TransactionQuery(keyword: '2', timeScope: TransactionTimeScope.all),
      now: clock.now(),
    );
    expect(result.items.map((item) => item.id).toSet(), {'2', '3'});
  });

  test('amount keyword 12 matches 12.00 and 12.50', () {
    final result = matcher.apply(
      transactions: [
        tx(id: '1', fen: 1200),
        tx(id: '2', fen: 1250),
        tx(id: '3', fen: 200),
      ],
      categories: categories,
      query: const TransactionQuery(keyword: '12', timeScope: TransactionTimeScope.all),
      now: clock.now(),
    );
    expect(result.items.map((item) => item.id).toSet(), {'1', '2'});
  });

  test('query totals subtract refunds and ignore transfers', () {
    final result = matcher.apply(
      transactions: [
        tx(id: 'e', fen: 1000, type: TransactionType.expense),
        tx(id: 'r', fen: 300, type: TransactionType.refund),
        tx(id: 't', fen: 5000, type: TransactionType.transfer),
        tx(id: 'i', fen: 2000, type: TransactionType.income, categoryId: 'salary'),
      ],
      categories: categories,
      query: const TransactionQuery(timeScope: TransactionTimeScope.all),
      now: clock.now(),
    );
    expect(result.expense.fen, 700);
    expect(result.income.fen, 2000);
    expect(result.count, 4);
  });

  test('all-time query keeps bills before 2020 and hides those after today', () {
    final result = matcher.apply(
      transactions: [
        tx(id: 'old', fen: 100, occurredAt: DateTime(2019, 12, 31, 12)),
        tx(id: 'ancient', fen: 300, occurredAt: DateTime(2008, 6, 1, 12)),
        tx(id: 'ok', fen: 100, occurredAt: DateTime(2020, 1, 1, 12)),
        tx(id: 'future', fen: 100, occurredAt: DateTime(2026, 12, 24, 12)),
      ],
      categories: categories,
      query: const TransactionQuery(timeScope: TransactionTimeScope.all),
      now: clock.now(),
    );
    // 日期不再有下限：补录的旧账也算进来，只有今天以后的才隐藏。
    expect(result.items.map((item) => item.id), ['ok', 'old', 'ancient']);
    expect(result.count, 3);
    expect(result.expense.fen, 500);
  });

  test('search rejects month after the current month and keeps dates before 2020', () async {
    final search = SearchTransactions(repo);
    final futureMonth = await search.call(
      query: TransactionQuery(
        timeScope: TransactionTimeScope.month,
        month: DateTime(2027, 1),
      ),
      now: clock.now(),
    );
    expect(futureMonth.isFailure, isTrue);

    // 自定义范围可以早于 2020。
    final oldCustom = await search.call(
      query: TransactionQuery(
        timeScope: TransactionTimeScope.custom,
        from: DateTime(2019, 12, 31),
        to: DateTime(2020, 1, 2),
      ),
      now: clock.now(),
    );
    expect(oldCustom.isSuccess, isTrue);

    // 开始晚于结束、或者结束在今天之后，仍然拒绝。
    final reversed = await search.call(
      query: TransactionQuery(
        timeScope: TransactionTimeScope.custom,
        from: DateTime(2020, 1, 2),
        to: DateTime(2019, 12, 31),
      ),
      now: clock.now(),
    );
    expect(reversed.isFailure, isTrue);
    final afterToday = await search.call(
      query: TransactionQuery(
        timeScope: TransactionTimeScope.custom,
        from: DateTime(2026, 12, 20),
        to: DateTime(2026, 12, 25),
      ),
      now: clock.now(),
    );
    expect(afterToday.isFailure, isTrue);
  });

  test('search accepts months before 2020 and rejects negative amounts', () async {
    final search = SearchTransactions(repo);
    final month = await search.call(
      query: TransactionQuery(
        timeScope: TransactionTimeScope.month,
        month: DateTime(2019, 12),
      ),
      now: clock.now(),
    );
    expect(month.isSuccess, isTrue);

    final negative = await search.call(
      query: const TransactionQuery(minFen: -1, timeScope: TransactionTimeScope.all),
      now: clock.now(),
    );
    expect(negative.isFailure, isTrue);
  });

  test('duplicate delete ids count once and restore once', () async {
    final id = await add(type: TransactionType.expense, amount: '8', categoryId: 'food');
    final deleted = await DeleteTransactions(repo).call([id, id]);
    expect(deleted.requireValue.deleted, hasLength(1));
    expect(deleted.requireValue.skippedMissing, 0);

    final restored = await RestoreTransactions(repo).call(deleted.requireValue.deleted);
    expect(restored.requireValue, 1);
    expect(await repo.listTransactions(), hasLength(1));
  });

  test('missing ids are skipped by recategorize and reaccount', () async {
    final id = await add(type: TransactionType.expense, amount: '8', categoryId: 'food');
    final recategorized = await RecategorizeTransactions(repo, clock).call(
      RecategorizeTransactionsCommand(ids: [id, 'missing'], categoryId: 'transport'),
    );
    expect(recategorized.requireValue.updated, 1);
    expect(recategorized.requireValue.skipped, 1);

    final reaccounted = await ReaccountTransactions(repo, clock).call(
      ReaccountTransactionsCommand(ids: [id, 'missing'], accountId: 'wechat'),
    );
    expect(reaccounted.requireValue.updated, 1);
    expect(reaccounted.requireValue.skipped, 1);
  });

  test('remember merchants skips blank names and stores real merchants', () async {
    final named = await add(
      type: TransactionType.expense,
      amount: '8',
      categoryId: 'food',
      merchant: '面馆',
    );
    final blank = await add(
      type: TransactionType.expense,
      amount: '9',
      categoryId: 'food',
      merchant: '未填写商户',
    );
    await RecategorizeTransactions(repo, clock).call(
      RecategorizeTransactionsCommand(
        ids: [named, blank],
        categoryId: 'transport',
        rememberMerchants: true,
      ),
    );
    expect(await repo.findRememberedCategory('面馆'), 'transport');
    expect(await repo.findRememberedCategory(''), isNull);
    expect(await repo.findRememberedCategory('未填写商户'), isNull);
  });

  test('recategorize still succeeds if merchant memory fails after save', () async {
    final failing = _FailingMemoryRepo();
    await failing.ensureSeeded();
    final created = await AddManualEntry(failing, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '8',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    final id = created.requireValue.id;
    failing.failRemember = true;
    final result = await RecategorizeTransactions(failing, clock).call(
      RecategorizeTransactionsCommand(
        ids: [id],
        categoryId: 'transport',
        rememberMerchants: true,
      ),
    );
    expect(result.isSuccess, isTrue);
    expect((await failing.findTransaction(id))!.categoryId, 'transport');
  });

  test('restore fails when the same id already exists', () async {
    final id = await add(type: TransactionType.expense, amount: '8', categoryId: 'food');
    final original = (await repo.findTransaction(id))!;
    await DeleteTransactions(repo).call([id]);
    await repo.saveTransaction(original);
    final restored = await RestoreTransactions(repo).call([original]);
    expect(restored.failure.message, '账单已存在，无法撤销');
  });

  test('partial import undo keeps modified bills and leaves batch undoable', () async {
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
      ['2026-12-21', '支出', '9.00', '餐饮', '微信', '便利店'],
    ]);
    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    final batchId = (await CommitLedgerImport(repo, clock).call(preview.requireValue)).requireValue.batchId!;
    final imported = await repo.listTransactions();
    final edited = imported.firstWhere((item) => item.merchant == '面馆');
    await UpdateTransaction(repo, clock).call(
      UpdateTransactionCommand(
        id: edited.id,
        type: edited.type,
        amountYuan: '16.00',
        accountId: edited.accountId,
        categoryId: edited.categoryId,
        merchant: edited.merchant,
        note: '改过',
        occurredAt: edited.occurredAt,
      ),
    );

    final undone = await UndoImportBatch(repo, clock).call(UndoImportBatchCommand(batchId: batchId));
    expect(undone.requireValue.deleted, hasLength(1));
    expect(undone.requireValue.keptModified, 1);
    expect((await repo.listTransactions()).single.merchant, '面馆');
    expect((await repo.findImportBatch(batchId))!.undone, isFalse);

    final snapshot = await GetImportBatchSnapshot(repo).call(batchId);
    expect(snapshot!.status.name, 'partiallyEdited');
  });

  test('undo marks batch undone when user already deleted every imported bill', () async {
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);
    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    final batchId = (await CommitLedgerImport(repo, clock).call(preview.requireValue)).requireValue.batchId!;
    final imported = (await repo.listTransactions()).single;
    await repo.deleteTransaction(imported.id);

    final undone = await UndoImportBatch(repo, clock).call(UndoImportBatchCommand(batchId: batchId));
    expect(undone.requireValue.deleted, isEmpty);
    expect((await repo.findImportBatch(batchId))!.undone, isTrue);
  });

  test('undo import does not delete categories created during import', () async {
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '夜宵', '微信', '烧烤'],
    ]);
    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    final batchId = (await CommitLedgerImport(repo, clock).call(preview.requireValue)).requireValue.batchId!;
    expect((await repo.listCategories()).any((item) => item.name == '夜宵'), isTrue);

    await UndoImportBatch(repo, clock).call(UndoImportBatchCommand(batchId: batchId));
    expect(await repo.listTransactions(), isEmpty);
    expect((await repo.listCategories()).any((item) => item.name == '夜宵'), isTrue);
  });

  test('import still succeeds if merchant memory fails after commit', () async {
    final failing = _FailingMemoryRepo(failRemember: true);
    await failing.ensureSeeded();
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);
    final preview = await PreviewLedgerImport(failing, clock).call(fileName: 'a.csv', table: table);
    final committed = await CommitLedgerImport(failing, clock).call(preview.requireValue);
    expect(committed.isSuccess, isTrue);
    expect(await failing.listTransactions(), hasLength(1));
    expect(await failing.listImportBatches(), hasLength(1));
  });

  test('undoing an already undone import fails without changing bills', () async {
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);
    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    final batchId = (await CommitLedgerImport(repo, clock).call(preview.requireValue)).requireValue.batchId!;
    await UndoImportBatch(repo, clock).call(UndoImportBatchCommand(batchId: batchId));
    final again = await UndoImportBatch(repo, clock).call(UndoImportBatchCommand(batchId: batchId));
    expect(again.failure.message, '这次导入已经撤销过了');
    expect(await repo.listTransactions(), isEmpty);
  });

  test('undo import keeps bills if marking the batch undone fails', () async {
    final exploding = _FailingMemoryRepo(failSaveBatch: true);
    await exploding.ensureSeeded();
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);
    final preview = await PreviewLedgerImport(exploding, clock).call(fileName: 'a.csv', table: table);
    final batchId = (await CommitLedgerImport(exploding, clock).call(preview.requireValue)).requireValue.batchId!;

    final undone = await UndoImportBatch(exploding, clock).call(UndoImportBatchCommand(batchId: batchId));
    expect(undone.isFailure, isTrue);
    expect(await exploding.listTransactions(), hasLength(1));
    expect((await exploding.findImportBatch(batchId))!.undone, isFalse);
  });

  test('in-memory import commit rolls back if a bill write fails midway', () async {
    final failing = _FailingMemoryRepo(failNthSaveTransaction: 2);
    await failing.ensureSeeded();
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '夜宵', '微信', '烧烤'],
      ['2026-12-21', '支出', '9.00', '夜宵', '微信', '便利店'],
    ]);
    final preview = await PreviewLedgerImport(failing, clock).call(fileName: 'a.csv', table: table);
    final committed = await CommitLedgerImport(failing, clock).call(preview.requireValue);
    expect(committed.isFailure, isTrue);
    expect(await failing.listTransactions(), isEmpty);
    expect(await failing.listImportBatches(), isEmpty);
    expect((await failing.listCategories()).any((item) => item.name == '夜宵'), isFalse);
  });

  test('delete summary counts transfer separately from expense', () {
    final summary = const LedgerBatchSummarizer().summarize([
      tx(id: 'e', fen: 1000),
      tx(id: 't', fen: 2000, type: TransactionType.transfer),
      tx(id: 'r', fen: 200, type: TransactionType.refund),
    ]);
    expect(summary.count, 3);
    expect(summary.expense.fen, 800);
    expect(summary.transferCount, 1);
  });
}
