import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculator = LedgerCalculator();
  final now = DateTime(2026, 12, 22, 15);

  LedgerTransaction tx({
    required String id,
    required TransactionType type,
    required int fen,
    required DateTime at,
  }) {
    return LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: at,
      accountId: 'wechat',
      categoryId: 'food',
      merchant: '测试',
      note: '',
      source: EntrySource.manual,
      fingerprint: id,
      createdAt: at,
      updatedAt: at,
    );
  }

  test('refund reduces expense and transfer is ignored', () {
    final summary = calculator.summarize(
      transactions: [
        tx(id: '1', type: TransactionType.expense, fen: 2000, at: now),
        tx(id: '2', type: TransactionType.refund, fen: 500, at: now),
        tx(id: '3', type: TransactionType.income, fen: 8000, at: now),
        tx(id: '4', type: TransactionType.transfer, fen: 3000, at: now),
      ],
      categories: const [
        Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
      ],
      now: now,
    );

    expect(summary.month, DateTime(2026, 12));
    expect(summary.todayExpense.fen, 1500);
    expect(summary.todayIncome.fen, 8000);
    expect(summary.todayBalance.fen, 6500);
  });

  test('本月合计和分类占比不算今天以后的账', () {
    // 时钟停在 12 月 22 日下午 3 点。今天晚些时候的账算已发生；明天及以后
    // 的还没有发生（时钟往回拨之后可能留下），不计入合计和分类占比。
    final summary = calculator.summarize(
      transactions: [
        tx(id: 'done', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 12, 20)),
        tx(id: 'today', type: TransactionType.expense, fen: 2000, at: DateTime(2026, 12, 22, 18)),
        tx(id: 'tomorrow', type: TransactionType.expense, fen: 4000, at: DateTime(2026, 12, 23)),
        tx(id: 'income-tomorrow', type: TransactionType.income, fen: 8000, at: DateTime(2026, 12, 30)),
      ],
      categories: const [
        Category(
          id: 'food',
          name: '餐饮',
          type: TransactionType.expense,
          sortOrder: 0,
        ),
      ],
      now: now,
      selectedMonth: DateTime(2026, 12),
    );
    expect(summary.monthExpense.fen, 3000);
    expect(summary.monthIncome.fen, 0);
    expect(summary.monthCategorySpend.single.categoryId, 'food');
    expect(summary.monthCategorySpend.single.amount.fen, 3000);
    // 今天之内的账照常算。
    expect(summary.todayExpense.fen, 2000);
  });
}
