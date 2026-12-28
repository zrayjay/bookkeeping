import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/ledger/reaccount_transactions.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/services/asset_calculator.dart';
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
        merchant: '测试',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    return created.requireValue.id;
  }

  test('reaccount skips transfers and updates balances', () async {
    final expenseId = await add(
      type: TransactionType.expense,
      amount: '20',
      categoryId: 'food',
      accountId: 'cash',
    );
    final transferId = await add(
      type: TransactionType.transfer,
      amount: '30',
      categoryId: 'other',
      accountId: 'wechat',
      counterAccountId: 'alipay',
    );

    final result = await ReaccountTransactions(repo, clock).call(
      ReaccountTransactionsCommand(ids: [expenseId, transferId], accountId: 'wechat'),
    );
    expect(result.requireValue.updated, 1);
    expect(result.requireValue.skippedTransfers, 1);
    expect((await repo.findTransaction(expenseId))!.accountId, 'wechat');
    expect((await repo.findTransaction(transferId))!.accountId, 'wechat');

    final balances = const AssetCalculator().balances(
      accounts: await repo.listAccounts(),
      transactions: await repo.listTransactions(),
    );
    expect(balances.firstWhere((item) => item.account.id == 'cash').balance.fen, 0);
    expect(balances.firstWhere((item) => item.account.id == 'wechat').balance.fen, -5000);
  });

  test('all transfers cannot be reaccounted', () async {
    final transferId = await add(
      type: TransactionType.transfer,
      amount: '30',
      categoryId: 'other',
      accountId: 'wechat',
      counterAccountId: 'alipay',
    );
    final result = await ReaccountTransactions(repo, clock).call(
      ReaccountTransactionsCommand(ids: [transferId], accountId: 'cash'),
    );
    expect(result.failure.message, '选中的都是转账，请单笔修改');
    expect((await repo.findTransaction(transferId))!.accountId, 'wechat');
  });

  test('missing account fails the whole batch', () async {
    final expenseId = await add(type: TransactionType.expense, amount: '12', categoryId: 'food');
    final result = await ReaccountTransactions(repo, clock).call(
      ReaccountTransactionsCommand(ids: [expenseId], accountId: 'missing'),
    );
    expect(result.failure.message, '请选择支付方式');
    expect((await repo.findTransaction(expenseId))!.accountId, 'cash');
  });
}
