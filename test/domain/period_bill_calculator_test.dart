import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/services/period_bill_calculator.dart';
import 'package:bookkeeping/domain/ledger/services/week_periods.dart';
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

  test('月账单和年账单不算今天以后的账', () {
    // 时钟停在 5 月 18 日上午 9 点。时钟往回拨之后，账本里可能留下「还没
    // 发生」的账：今天晚些时候的算已发生，明天及以后的、往后月份的不算。
    final summary = calculator.monthly(
      transactions: [
        tx(id: 'done', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 5, 10)),
        tx(id: 'today', type: TransactionType.expense, fen: 2000, at: DateTime(2026, 5, 18, 20)),
        tx(id: 'tomorrow', type: TransactionType.expense, fen: 4000, at: DateTime(2026, 5, 19)),
        tx(id: 'income-tomorrow', type: TransactionType.income, fen: 8000, at: DateTime(2026, 5, 25)),
        tx(id: 'next-month', type: TransactionType.expense, fen: 16000, at: DateTime(2026, 6, 2)),
      ],
      year: 2026,
      now: now,
    );
    final may = summary.months.first;
    expect(may.month, 5);
    expect(may.expense.fen, 3000);
    expect(may.income.fen, 0);
    // 5 月整年的合计里同样没有它们。
    expect(summary.expense.fen, 3000);
    expect(summary.income.fen, 0);

    final annual = calculator.annual(
      transactions: [
        tx(id: 'done', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 5, 10)),
        tx(id: 'tomorrow', type: TransactionType.expense, fen: 4000, at: DateTime(2026, 5, 19)),
      ],
      now: now,
    );
    expect(annual.years.single.year, 2026);
    expect(annual.years.single.expense.fen, 1000);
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

    // 只列出有数据的年份和今年；没有数据的年份（2023、2021）不出现。
    // 日期不再有下限，2019 年那一笔也要列出来。
    expect(summary.years.map((item) => item.year), [
      2026,
      2025,
      2024,
      2022,
      2020,
      2019,
    ]);
    expect(summary.years.first.expense.fen, 343336);
    expect(summary.years[2].income.fen, 1016160);
    expect(summary.years[2].expense.fen, 1500475);
    expect(summary.years[3].income.fen, 0);
    expect(summary.years[3].expense.fen, 0);
    // 2020 年：收入 130000，支出 92800。
    expect(summary.years[4].balance.fen, 37200);
    expect(summary.years.last.income.fen, 100);
    expect(summary.years.last.expense.fen, 0);
    expect(summary.income.fen, 1146260);
    expect(summary.expense.fen, 2232289);
    expect(summary.balance.fen, -1086029);
  });

  test('annual bills list years before 2020 that have data', () {
    final summary = calculator.annual(
      transactions: [
        tx(
          id: 'old',
          type: TransactionType.expense,
          fen: 1234,
          at: DateTime(2008, 8, 8),
        ),
        tx(
          id: 'older',
          type: TransactionType.income,
          fen: 500,
          at: DateTime(1999, 12, 31),
        ),
      ],
      now: now,
    );

    // 最早一笔在 1999 年，中间没有数据的年份都不列。
    expect(summary.years.map((item) => item.year), [2026, 2008, 1999]);
    expect(summary.years[1].expense.fen, 1234);
    expect(summary.years[2].income.fen, 500);
    expect(summary.income.fen, 500);
    expect(summary.expense.fen, 1234);
  });

  test('earliest selectable month follows the first bill, with no fixed floor', () {
    // 一笔账都没有：从本月开始。
    expect(
      calculator.earliestSelectableMonth(const [], now),
      DateTime(2026, 5),
    );
    // 最早一笔在 2019 年 12 月。
    expect(
      calculator.earliestSelectableMonth(
        [
          tx(id: 'a', type: TransactionType.expense, fen: 1, at: DateTime(2024, 3, 4)),
          tx(id: 'b', type: TransactionType.expense, fen: 1, at: DateTime(2019, 12, 31)),
        ],
        now,
      ),
      DateTime(2019, 12),
    );
    // 很早以前的账也能作为起点。
    expect(
      calculator.earliestSelectableMonth(
        [
          tx(id: 'a', type: TransactionType.expense, fen: 1, at: DateTime(1999, 7, 1)),
        ],
        now,
      ),
      DateTime(1999, 7),
    );
    // 只有今年有账，且账在本月之后：不算，起点仍是本月。
    expect(
      calculator.earliestSelectableMonth(
        [
          tx(id: 'a', type: TransactionType.expense, fen: 1, at: DateTime(2026, 9, 1)),
        ],
        now,
      ),
      DateTime(2026, 5),
    );
    // 只有今年有账，且在本月或之前：起点是那笔账所在的月份。
    expect(
      calculator.earliestSelectableMonth(
        [
          tx(id: 'a', type: TransactionType.expense, fen: 1, at: DateTime(2026, 2, 1)),
        ],
        now,
      ),
      DateTime(2026, 2),
    );
  });

  test('annual bills still show the current year when the ledger is empty', () {
    final summary = calculator.annual(transactions: const [], now: now);

    expect(summary.years.map((item) => item.year), [2026]);
    expect(summary.income.fen, 0);
    expect(summary.expense.fen, 0);
    expect(summary.balance.fen, 0);
  });
  group('neighbourYear', () {
    final bills = [
      tx(id: 'now', type: TransactionType.expense, fen: 100, at: DateTime(2026, 3, 1)),
      tx(id: 'old', type: TransactionType.expense, fen: 100, at: DateTime(2024, 1, 2)),
      tx(id: 'first', type: TransactionType.expense, fen: 100, at: DateTime(1999, 7, 1)),
    ];
    final now = DateTime(2026, 12, 23, 9);

    test('在有账的年份之间跳，中间没账的年份跳过', () {
      expect(calculator.neighbourYear(2026, -1, transactions: bills, now: now), 2024);
      expect(calculator.neighbourYear(2024, -1, transactions: bills, now: now), 1999);
      expect(calculator.neighbourYear(2024, 1, transactions: bills, now: now), 2026);
    });

    test('两头都是 null', () {
      expect(calculator.neighbourYear(2026, 1, transactions: bills, now: now), isNull);
      expect(calculator.neighbourYear(1999, -1, transactions: bills, now: now), isNull);
    });

    test('当前年份没有账时（不可能出现，但兜底），从今年出发', () {
      expect(calculator.neighbourYear(2025, -1, transactions: bills, now: now), 2024);
    });
  });

  group('neighbourMonth', () {
    final bills = [
      tx(id: 'first', type: TransactionType.expense, fen: 100, at: DateTime(1999, 3, 17)),
      tx(id: 'now', type: TransactionType.expense, fen: 100, at: DateTime(2026, 12, 1)),
    ];
    final now = DateTime(2026, 12, 23, 9);

    test('按月走，跨年时落到相邻月份', () {
      expect(
        calculator.neighbourMonth(DateTime(2026, 1), -1, transactions: bills, now: now),
        DateTime(2025, 12),
      );
      expect(
        calculator.neighbourMonth(DateTime(2020, 6), 1, transactions: bills, now: now),
        DateTime(2020, 7),
      );
    });

    test('本月之后没有下个月，第一笔账之前没有上个月', () {
      expect(
        calculator.neighbourMonth(DateTime(2026, 12), 1, transactions: bills, now: now),
        isNull,
      );
      expect(
        calculator.neighbourMonth(DateTime(1999, 3), -1, transactions: bills, now: now),
        isNull,
      );
    });
  });

  group('earliestSelectableWeek', () {
    LedgerTransaction bill(DateTime at) =>
        tx(id: 'tx', type: TransactionType.expense, fen: 100, at: at);

    test('是第一笔账所在的那一周', () {
      // 1999-07-01 在第 26 周（周一是 1999-06-28）。
      final week = calculator.earliestSelectableWeek(
        [bill(DateTime(2026, 12, 22)), bill(DateTime(1999, 7, 1)), bill(DateTime(2024, 1, 2))],
        DateTime(2026, 12, 23, 9),
      );
      expect(week, weekOfYear(1999, 26));
    });

    test('没有账、或者只有将来的账时，是本周', () {
      final today = DateTime(2026, 12, 23, 9);
      expect(calculator.earliestSelectableWeek([], today), weekOfYear(2026, 52));
      expect(
        calculator.earliestSelectableWeek([bill(DateTime(2027, 1, 5))], today),
        weekOfYear(2026, 52),
      );
    });

    test('将来的账不参与，只看今天及以前的账', () {
      // 2026-12-10 是周四，在第 50 周。
      final week = calculator.earliestSelectableWeek(
        [bill(DateTime(2026, 12, 30)), bill(DateTime(2026, 12, 10))],
        DateTime(2026, 12, 23, 9),
      );
      expect(week, weekOfYear(2026, 50));
    });

    test('跟着第一笔账走，没有写死的年份下限', () {
      final week = calculator.earliestSelectableWeek(
        [bill(DateTime(1970, 3, 15))],
        DateTime(2026, 12, 23, 9),
      );
      expect(week, weekOf(DateTime(1970, 3, 15)));
      expect(week.year, 1970);
    });
  });
}
