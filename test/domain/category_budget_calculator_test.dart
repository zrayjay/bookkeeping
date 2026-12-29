import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/services/category_budget_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('category budget subtracts refunds and ignores other months', () {
    const categories = [
      Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
      Category(id: 'transport', name: '交通', type: TransactionType.expense, sortOrder: 2),
    ];
    final items = const CategoryBudgetCalculator().summarize(
      categories: categories,
      budgets: const {'food': 10000, 'transport': 5000},
      month: DateTime(2026, 12),
      transactions: [
        LedgerTransaction(
          id: '1',
          type: TransactionType.expense,
          amount: const Money.fromFen(3000),
          occurredAt: DateTime(2026, 12, 2),
          accountId: 'cash',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          source: EntrySource.manual,
          fingerprint: 'a',
          createdAt: DateTime(2026, 12, 2),
          updatedAt: DateTime(2026, 12, 2),
        ),
        LedgerTransaction(
          id: '2',
          type: TransactionType.refund,
          amount: const Money.fromFen(500),
          occurredAt: DateTime(2026, 12, 3),
          accountId: 'cash',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          source: EntrySource.manual,
          fingerprint: 'b',
          createdAt: DateTime(2026, 12, 3),
          updatedAt: DateTime(2026, 12, 3),
        ),
        LedgerTransaction(
          id: '3',
          type: TransactionType.expense,
          amount: const Money.fromFen(2000),
          occurredAt: DateTime(2026, 11, 30),
          accountId: 'cash',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          source: EntrySource.manual,
          fingerprint: 'c',
          createdAt: DateTime(2026, 11, 30),
          updatedAt: DateTime(2026, 11, 30),
        ),
      ],
    );

    expect(items, hasLength(2));
    expect(items.first.spentFen, 2500);
    expect(items.first.remainingFen, 7500);
    expect(items.last.spentFen, 0);
  });
}
