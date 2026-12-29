import 'package:bookkeeping/application/ledger/account_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
  });

  test('creates a custom account and rejects duplicate names', () async {
    final save = SaveAccount(repo);
    final created = await save.call(name: '信用卡');
    expect(created.isSuccess, isTrue);
    expect(created.requireValue.name, '信用卡');
    expect(created.requireValue.iconKey, 'credit');

    final duplicated = await save.call(name: '信用卡');
    expect(duplicated.isFailure, isTrue);
    expect(duplicated.failure.message, '已有同名支付方式');
  });

  test('renames an account and keeps its id', () async {
    final renamed = await SaveAccount(repo).call(id: 'cash', name: '钱包');
    expect(renamed.requireValue.name, '钱包');
    expect(renamed.requireValue.id, 'cash');
    expect(renamed.requireValue.iconKey, 'cash');
  });

  test('saves a chosen icon and rejects unknown icons', () async {
    final created = await SaveAccount(repo).call(name: '饭卡', iconKey: 'campus');
    expect(created.requireValue.iconKey, 'campus');

    final updated = await SaveAccount(repo).call(
      id: created.requireValue.id,
      name: '饭卡',
      iconKey: 'meal',
    );
    expect(updated.requireValue.iconKey, 'meal');

    final invalid = await SaveAccount(repo).call(name: '购物卡', iconKey: 'not-an-icon');
    expect(invalid.isFailure, isTrue);
    expect(invalid.failure.message, '请选择支付方式图标');
  });

  test('reorder keeps each account icon', () async {
    final result = await ReorderAccounts(repo).call(['cash', 'wechat', 'alipay', 'bank']);
    expect(result.isSuccess, isTrue);
    final accounts = await repo.listAccounts();
    expect(accounts.map((item) => item.iconKey).toList(), ['cash', 'wechat', 'alipay', 'bank']);
  });

  test('deletes a used account and reassigns records', () async {
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18',
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 23),
      ),
    );

    final deleted = await DeleteAccount(repo).call('wechat');
    expect(deleted.isSuccess, isTrue);
    final accounts = await repo.listAccounts();
    expect(accounts.any((item) => item.id == 'wechat'), isFalse);
    final txs = await repo.listTransactions();
    expect(txs.single.accountId, 'cash');
  });

  test('keeps at least one account', () async {
    for (final id in ['wechat', 'alipay', 'bank']) {
      expect((await DeleteAccount(repo).call(id)).isSuccess, isTrue);
    }
    final deleted = await DeleteAccount(repo).call('cash');
    expect(deleted.isFailure, isTrue);
    expect(deleted.failure.message, '至少保留一个支付方式');
  });

  test('reorders accounts', () async {
    final result = await ReorderAccounts(repo).call(['cash', 'wechat', 'alipay', 'bank']);
    expect(result.isSuccess, isTrue);
    final accounts = await repo.listAccounts();
    expect(accounts.map((item) => item.id).toList(), ['cash', 'wechat', 'alipay', 'bank']);
  });
}
