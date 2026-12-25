import 'package:bookkeeping/application/ledger/category_commands.dart';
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

  test('creates a custom category and rejects duplicate names', () async {
    final save = SaveCategory(repo);
    final created = await save.call(name: '宠物', type: TransactionType.expense);
    expect(created.isSuccess, isTrue);
    expect(created.requireValue.name, '宠物');
    expect(created.requireValue.iconKey, 'game');

    final duplicated = await save.call(name: '宠物', type: TransactionType.expense);
    expect(duplicated.isFailure, isTrue);
    expect(duplicated.failure.message, '已有同名分类');

    final incomeSameName = await save.call(name: '宠物', type: TransactionType.income);
    expect(incomeSameName.isSuccess, isTrue);
  });

  test('renames a category and keeps its type', () async {
    final save = SaveCategory(repo);
    final renamed = await save.call(id: 'food', name: '吃饭', type: TransactionType.expense);
    expect(renamed.requireValue.name, '吃饭');
    expect(renamed.requireValue.type, TransactionType.expense);
    expect(renamed.requireValue.id, 'food');
    expect(renamed.requireValue.iconKey, 'restaurant');
  });

  test('saves the selected category icon', () async {
    final save = SaveCategory(repo);
    final created = await save.call(name: '旅行', type: TransactionType.expense, iconKey: 'flight');
    expect(created.requireValue.iconKey, 'flight');
    final updated = await save.call(
      id: created.requireValue.id,
      name: '旅行',
      type: TransactionType.expense,
      iconKey: 'hotel',
    );
    expect(updated.requireValue.iconKey, 'hotel');
  });

  test('deletes a used category and reassigns records', () async {
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 23),
      ),
    );

    final deleted = await DeleteCategory(repo).call('food');
    expect(deleted.isSuccess, isTrue);
    final categories = await repo.listCategories();
    expect(categories.any((item) => item.id == 'food'), isFalse);
    final txs = await repo.listTransactions();
    expect(txs.single.categoryId, 'other');
    expect(await repo.findRememberedCategory('食堂'), 'other');
  });

  test('keeps at least one category of each type', () async {
    expect((await DeleteCategory(repo).call('salary')).isSuccess, isTrue);
    final deleted = await DeleteCategory(repo).call('income_other');
    expect(deleted.isFailure, isTrue);
    expect(deleted.failure.message, '至少保留一个收入分类');
  });

  test('reorders categories within its type', () async {
    final result = await ReorderCategories(repo).call(
      type: TransactionType.expense,
      orderedIds: ['other', 'food', 'transport', 'daily', 'shopping', 'housing', 'medical', 'fun'],
    );
    expect(result.isSuccess, isTrue);
    final expenses = (await repo.listCategories()).where((item) => item.type == TransactionType.expense).toList();
    expect(expenses.map((item) => item.id).toList(), ['other', 'food', 'transport', 'daily', 'shopping', 'housing', 'medical', 'fun']);
    final income = (await repo.listCategories()).where((item) => item.type == TransactionType.income).toList();
    expect(income.map((item) => item.id).toList(), ['salary', 'income_other']);
  });
}
