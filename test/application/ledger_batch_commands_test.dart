import 'package:bookkeeping/application/ledger/ledger_batch_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/entities/transaction_query.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_calculator.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;
  final clock = FixedClock(DateTime(2026, 12, 23, 10));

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
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    return created.requireValue.id;
  }

  test('search rejects inverted amount and date ranges', () async {
    final search = SearchTransactions(repo);
    final amount = await search.call(
      query: const TransactionQuery(minFen: 2000, maxFen: 1000),
      now: clock.now(),
    );
    expect(amount.failure.message, '最低金额不能大于最高金额');

    final dates = await search.call(
      query: TransactionQuery(
        timeScope: TransactionTimeScope.custom,
        from: DateTime(2026, 12, 20),
        to: DateTime(2026, 12, 10),
      ),
      now: clock.now(),
    );
    expect(dates.failure.message, '开始日期不能晚于结束日期');
  });

  test('mixed income and expense cannot be recategorized together', () async {
    final expenseId = await add(type: TransactionType.expense, amount: '12', categoryId: 'food');
    final incomeId = await add(
      type: TransactionType.income,
      amount: '20',
      categoryId: 'salary',
      merchant: '公司',
    );

    final result = await RecategorizeTransactions(repo, clock).call(
      RecategorizeTransactionsCommand(
        ids: [expenseId, incomeId],
        categoryId: 'transport',
      ),
    );
    expect(result.failure.message, '收入和支出要分开改');
    expect((await repo.findTransaction(expenseId))!.categoryId, 'food');
  });

  test('transfer and refund only accept expense categories', () async {
    final transferId = await add(
      type: TransactionType.transfer,
      amount: '30',
      categoryId: 'other',
      accountId: 'wechat',
      counterAccountId: 'alipay',
    );
    final refundId = await add(
      type: TransactionType.refund,
      amount: '8',
      categoryId: 'food',
    );

    final rejected = await RecategorizeTransactions(repo, clock).call(
      RecategorizeTransactionsCommand(
        ids: [transferId, refundId],
        categoryId: 'salary',
      ),
    );
    expect(rejected.failure.message, '分类和收支类型不一致');

    final updated = await RecategorizeTransactions(repo, clock).call(
      RecategorizeTransactionsCommand(
        ids: [transferId, refundId],
        categoryId: 'transport',
      ),
    );
    expect(updated.requireValue.updated, 2);
    expect((await repo.findTransaction(transferId))!.categoryId, 'transport');
    expect((await repo.findTransaction(refundId))!.categoryId, 'transport');
  });

  test('batch delete updates summary and restore brings the same bill back', () async {
    final id = await add(type: TransactionType.expense, amount: '18.50', categoryId: 'food');
    final deleted = await DeleteTransactions(repo).call([id]);
    expect(deleted.requireValue.deleted, hasLength(1));
    expect(await repo.listTransactions(), isEmpty);

    final summary = const LedgerCalculator().summarize(
      transactions: await repo.listTransactions(),
      categories: await repo.listCategories(),
      now: clock.now(),
      selectedMonth: DateTime(2026, 12),
    );
    expect(summary.monthExpense.fen, 0);

    final snapshot = deleted.requireValue.deleted.single;
    final restored = await RestoreTransactions(repo).call([snapshot]);
    expect(restored.requireValue, 1);
    final saved = await repo.findTransaction(id);
    expect(saved!.fingerprint, snapshot.fingerprint);
    expect(saved.amount.fen, 1850);
    expect(saved.occurredAt, snapshot.occurredAt);
  });

  test('restore fails when another bill already uses the same fingerprint', () async {
    final id = await add(type: TransactionType.expense, amount: '9', categoryId: 'food');
    final original = (await repo.findTransaction(id))!;
    await DeleteTransactions(repo).call([id]);
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'other-id',
        type: original.type,
        amount: original.amount,
        occurredAt: original.occurredAt,
        accountId: original.accountId,
        categoryId: original.categoryId,
        merchant: original.merchant,
        note: original.note,
        source: original.source,
        fingerprint: original.fingerprint,
        createdAt: original.createdAt,
        updatedAt: original.updatedAt,
      ),
    );

    final restored = await RestoreTransactions(repo).call([original]);
    expect(restored.isFailure, isTrue);
    expect(restored.failure.message, '账本里已有同一笔，无法撤销删除');
    expect(await repo.findTransaction(original.id), isNull);
    expect(await repo.findTransaction('other-id'), isNotNull);
  });

  test('already categorized bills are skipped', () async {
    final id = await add(type: TransactionType.expense, amount: '6', categoryId: 'food');
    final result = await RecategorizeTransactions(repo, clock).call(
      RecategorizeTransactionsCommand(ids: [id], categoryId: 'food'),
    );
    expect(result.requireValue.updated, 0);
    expect(result.requireValue.skipped, 1);
  });
}
