import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;
  final clock = FixedClock(DateTime(2026, 12, 23, 10));

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
  });

  test('updates amount, merchant, category and date of an existing entry', () async {
    final created = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    final updated = await UpdateTransaction(repo, clock).call(
      UpdateTransactionCommand(
        id: created.requireValue.id,
        type: TransactionType.expense,
        amountYuan: '26.50',
        accountId: 'wechat',
        categoryId: 'transport',
        merchant: '地铁',
        note: '晚归',
        occurredAt: DateTime(2026, 12, 21, 12),
      ),
    );

    expect(updated.isSuccess, isTrue);
    final saved = await repo.findTransaction(created.requireValue.id);
    expect(saved!.amount.fen, 2650);
    expect(saved.merchant, '地铁');
    expect(saved.categoryId, 'transport');
    expect(saved.accountId, 'wechat');
    expect(saved.note, '晚归');
    expect(saved.occurredAt, DateTime(2026, 12, 21, 12));
    expect(saved.source, created.requireValue.source);
    expect(saved.fingerprint, created.requireValue.fingerprint);
  });

  test('rejects an income category on an expense entry', () async {
    final created = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '8',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 23),
      ),
    );
    final updated = await UpdateTransaction(repo, clock).call(
      UpdateTransactionCommand(
        id: created.requireValue.id,
        type: TransactionType.expense,
        amountYuan: '8',
        accountId: 'cash',
        categoryId: 'income_other',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 23),
      ),
    );
    expect(updated.isFailure, isTrue);
    expect(updated.failure.message, '分类和收支类型不一致');
  });

  test('can change an expense into income or transfer', () async {
    final created = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );

    final asIncome = await UpdateTransaction(repo, clock).call(
      UpdateTransactionCommand(
        id: created.requireValue.id,
        type: TransactionType.income,
        amountYuan: '18.00',
        accountId: 'cash',
        categoryId: 'salary',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    expect(asIncome.isSuccess, isTrue);
    expect(asIncome.requireValue.type, TransactionType.income);
    expect(asIncome.requireValue.categoryId, 'salary');
    expect(asIncome.requireValue.counterAccountId, isNull);

    final asTransfer = await UpdateTransaction(repo, clock).call(
      UpdateTransactionCommand(
        id: created.requireValue.id,
        type: TransactionType.transfer,
        amountYuan: '18.00',
        accountId: 'cash',
        counterAccountId: 'wechat',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    expect(asTransfer.isSuccess, isTrue);
    expect(asTransfer.requireValue.type, TransactionType.transfer);
    expect(asTransfer.requireValue.counterAccountId, 'wechat');
  });

  test('rejects an income category on a transfer entry', () async {
    final created = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    final updated = await UpdateTransaction(repo, clock).call(
      UpdateTransactionCommand(
        id: created.requireValue.id,
        type: TransactionType.transfer,
        amountYuan: '18.00',
        accountId: 'cash',
        counterAccountId: 'wechat',
        categoryId: 'salary',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    expect(updated.isFailure, isTrue);
    expect(updated.failure.message, '分类和收支类型不一致');
  });
}
