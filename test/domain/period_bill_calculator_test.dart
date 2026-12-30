import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/services/period_bill_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculator = PeriodBillCalculator();
  final now = DateTime(2026, 5, 18, 9);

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
      categoryId: type == TransactionType.income ? 'salary' : 'food',
      merchant: '测试',
      note: '',
      source: EntrySource.manual,
      fingerprint: id,
      createdAt: at,
      updatedAt: at,
    );
  }

  test(
    'monthly bills sum income, refund-adjusted expense and ignore transfers',
    () {
      final summary = calculator.monthly(
        transactions: [
          tx(
            id: '1',
            type: TransactionType.expense,
            fen: 24788,
            at: DateTime(2026, 5, 3),
          ),
          tx(
            id: '2',
            type: TransactionType.refund,
            fen: 2000,
            at: DateTime(2026, 5, 4),
          ),
          tx(
            id: '3',
            type: TransactionType.income,
            fen: 10000,
            at: DateTime(2026, 3, 8),
          ),
          tx(
            id: '4',
            type: TransactionType.expense,
            fen: 296629,
            at: DateTime(2026, 3, 9),
          ),
          tx(
            id: '5',
            type: TransactionType.transfer,
            fen: 5000,
            at: DateTime(2026, 5, 6),
          ),
          tx(
            id: '6',
            type: TransactionType.expense,
            fen: 9999,
            at: DateTime(2026, 6, 1),
          ),
        ],
        year: 2026,
        now: now,
      );

      expect(summary.year, 2026);
      expect(summary.months.map((item) => item.month), [5, 4, 3, 2, 1]);
      expect(summary.months.first.expense.fen, 22788);
      expect(summary.months.first.balance.fen, -22788);
      expect(summary.months[2].income.fen, 10000);
      expect(summary.months[2].expense.fen, 296629);
      expect(summary.income.fen, 10000);
      expect(summary.expense.fen, 319417);
      expect(summary.balance.fen, -309417);
    },
  );

  test('past year monthly bills include all twelve months', () {
    final summary = calculator.monthly(
      transactions: [
        tx(
          id: '1',
          type: TransactionType.income,
          fen: 130000,
          at: DateTime(2020, 12, 2),
        ),
      ],
      year: 2020,
      now: now,
    );

    expect(summary.months, hasLength(12));
    expect(summary.months.first.month, 12);
    expect(summary.months.last.month, 1);
    expect(summary.income.fen, 130000);
    expect(summary.balance.fen, 130000);
  });

  test('annual bills keep current year and years with ledger data', () {
    final summary = calculator.annual(
      transactions: [
        tx(
          id: '1',
          type: TransactionType.expense,
          fen: 343336,
          at: DateTime(2026, 5, 2),
        ),
        tx(
          id: '2',
          type: TransactionType.expense,
          fen: 8000,
          at: DateTime(2026, 8, 2),
        ),
        tx(
          id: '3',
          type: TransactionType.expense,
          fen: 295678,
          at: DateTime(2025, 11, 2),
        ),
        tx(
          id: '4',
          type: TransactionType.income,
          fen: 1016160,
          at: DateTime(2024, 6, 2),
        ),
        tx(
          id: '5',
          type: TransactionType.expense,
          fen: 1500475,
          at: DateTime(2024, 7, 2),
        ),
        tx(
          id: '6',
          type: TransactionType.income,
          fen: 130000,
          at: DateTime(2020, 1, 2),
        ),
        tx(
          id: '7',
          type: TransactionType.expense,
          fen: 92800,
          at: DateTime(2020, 2, 2),
        ),
        tx(
          id: '8',
          type: TransactionType.income,
          fen: 100,
          at: DateTime(2019, 12, 2),
        ),
        tx(
          id: '9',
          type: TransactionType.transfer,
          fen: 5000,
          at: DateTime(2022, 4, 2),
        ),
      ],
      now: now,
    );

    expect(summary.years.map((item) => item.year), [
      2026,
      2025,
      2024,
      2022,
      2020,
    ]);
    expect(summary.years.first.expense.fen, 343336);
    expect(summary.years[2].income.fen, 1016160);
    expect(summary.years[2].expense.fen, 1500475);
    expect(summary.years[3].income.fen, 0);
    expect(summary.years[3].expense.fen, 0);
    expect(summary.years.last.balance.fen, 37200);
    expect(summary.income.fen, 1146160);
    expect(summary.expense.fen, 2232289);
    expect(summary.balance.fen, -1086129);
  });

  test('annual bills still show the current year when the ledger is empty', () {
    final summary = calculator.annual(transactions: const [], now: now);

    expect(summary.years.map((item) => item.year), [2026]);
    expect(summary.income.fen, 0);
    expect(summary.expense.fen, 0);
    expect(summary.balance.fen, 0);
  });
}
