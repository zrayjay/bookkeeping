import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/entities/monthly_report.dart';
import 'package:bookkeeping/domain/ledger/services/monthly_report_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculator = MonthlyReportCalculator();
  // 时钟停在 2026 年 12 月 18 日上午 9 点。
  final now = DateTime(2026, 12, 18, 9);

  const categories = [
    Category(
      id: 'food',
      name: '餐饮',
      type: TransactionType.expense,
      sortOrder: 1,
      iconKey: 'restaurant',
    ),
    Category(
      id: 'transport',
      name: '交通',
      type: TransactionType.expense,
      sortOrder: 2,
      iconKey: 'bus',
    ),
    Category(
      id: 'housing',
      name: '居住',
      type: TransactionType.expense,
      sortOrder: 3,
      iconKey: 'home',
    ),
    Category(
      id: 'daily',
      name: '日用',
      type: TransactionType.expense,
      sortOrder: 4,
      iconKey: 'basket',
    ),
    Category(
      id: 'salary',
      name: '工资',
      type: TransactionType.income,
      sortOrder: 5,
      iconKey: 'salary',
    ),
  ];

  LedgerTransaction tx({
    required String id,
    required TransactionType type,
    required int fen,
    required DateTime at,
    String categoryId = 'food',
  }) {
    return LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: at,
      accountId: 'wechat',
      categoryId: categoryId,
      merchant: '测试',
      note: '',
      source: EntrySource.manual,
      fingerprint: id,
      createdAt: at,
      updatedAt: at,
    );
  }

  MonthlyReport report(
    List<LedgerTransaction> transactions, {
    DateTime? month,
  }) {
    return calculator.report(
      transactions: transactions,
      categories: categories,
      month: month ?? DateTime(2026, 12),
      now: now,
    );
  }

  test('本月合计、结余和上月结余：退款冲减支出，转账不算收支', () {
    final result = report([
      tx(id: '1', type: TransactionType.expense, fen: 300000, at: DateTime(2026, 12, 3)),
      tx(id: '2', type: TransactionType.expense, fen: 2450, at: DateTime(2026, 12, 10)),
      tx(id: '3', type: TransactionType.refund, fen: 500, at: DateTime(2026, 12, 11)),
      tx(
        id: '4',
        type: TransactionType.income,
        fen: 800000,
        categoryId: 'salary',
        at: DateTime(2026, 12, 5),
      ),
      tx(id: '5', type: TransactionType.transfer, fen: 3000, at: DateTime(2026, 12, 6)),
      tx(id: '6', type: TransactionType.expense, fen: 12000, at: DateTime(2026, 11, 20)),
      tx(
        id: '7',
        type: TransactionType.income,
        fen: 700000,
        categoryId: 'salary',
        at: DateTime(2026, 11, 10),
      ),
    ]);

    expect(result.month, DateTime(2026, 12));
    expect(result.income.fen, 800000);
    expect(result.expense.fen, 301950);
    expect(result.balance.fen, 498050);
    expect(result.previousMonth.month, 11);
    expect(result.previousBalance.fen, 688000);
  });

  test('今天以后的账不算', () {
    // 今天晚些时候的账算已发生；明天及以后的还没有发生（时钟往回拨之后
    // 可能留下），不进合计、分类和排行。
    final result = report([
      tx(id: 'done', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 12, 10)),
      tx(id: 'today', type: TransactionType.expense, fen: 2000, at: DateTime(2026, 12, 18, 20)),
      tx(id: 'tomorrow', type: TransactionType.expense, fen: 4000, at: DateTime(2026, 12, 19)),
      tx(
        id: 'later',
        type: TransactionType.income,
        fen: 8000,
        categoryId: 'salary',
        at: DateTime(2026, 12, 25),
      ),
      tx(id: 'next-month', type: TransactionType.expense, fen: 16000, at: DateTime(2027, 1, 2)),
    ]);

    expect(result.expense.fen, 3000);
    expect(result.income.fen, 0);
    expect(result.expenseRanking.map((item) => item.id), ['today', 'done']);
    expect(result.expenseCategories.single.amount.fen, 3000);
    expect(result.recentMonths.last.expense.fen, 3000);
  });

  test('支出分类按金额从大到小，只留大于 0 的', () {
    final result = report([
      tx(id: '1', type: TransactionType.expense, fen: 300000, at: DateTime(2026, 12, 3)),
      tx(id: '2', type: TransactionType.expense, fen: 120000, categoryId: 'transport', at: DateTime(2026, 12, 4)),
      tx(id: '3', type: TransactionType.expense, fen: 50000, categoryId: 'housing', at: DateTime(2026, 12, 5)),
      // 居住被退款冲平，不再列出。
      tx(id: '4', type: TransactionType.refund, fen: 50000, categoryId: 'housing', at: DateTime(2026, 12, 6)),
      // 分类已经删掉：显示「未分类」。
      tx(id: '5', type: TransactionType.expense, fen: 8000, categoryId: 'deleted', at: DateTime(2026, 12, 7)),
      tx(id: '6', type: TransactionType.expense, fen: 7000, at: DateTime(2026, 12, 8)),
      // 收入不进支出分类。
      tx(id: '7', type: TransactionType.income, fen: 800000, categoryId: 'salary', at: DateTime(2026, 12, 9)),
      // 今天以后的不算。
      tx(id: '8', type: TransactionType.expense, fen: 9999, categoryId: 'daily', at: DateTime(2026, 12, 20)),
    ]);

    expect(
      result.expenseCategories.map((item) => item.categoryName),
      ['餐饮', '交通', '未分类'],
    );
    expect(
      result.expenseCategories.map((item) => item.amount.fen),
      [307000, 120000, 8000],
    );
    expect(
      result.expenseCategories.map((item) => item.iconKey),
      ['restaurant', 'bus', ''],
    );
  });

  test('分类金额相同时按分类自己的排序排', () {
    final result = report([
      tx(id: '1', type: TransactionType.expense, fen: 120000, categoryId: 'housing', at: DateTime(2026, 12, 3)),
      tx(id: '2', type: TransactionType.expense, fen: 120000, categoryId: 'transport', at: DateTime(2026, 12, 4)),
    ]);

    expect(
      result.expenseCategories.map((item) => item.categoryName),
      ['交通', '居住'],
    );
  });

  test('收入分类只算收入', () {
    final result = report([
      tx(id: '1', type: TransactionType.income, fen: 800000, categoryId: 'salary', at: DateTime(2026, 12, 10)),
      tx(id: '2', type: TransactionType.income, fen: 200000, categoryId: 'salary', at: DateTime(2026, 12, 11)),
      tx(id: '3', type: TransactionType.income, fen: 50000, categoryId: 'bonus', at: DateTime(2026, 12, 12)),
      tx(id: '4', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 12, 13)),
    ]);

    expect(
      result.incomeCategories.map((item) => item.categoryName),
      ['工资', '未分类'],
    );
    expect(
      result.incomeCategories.map((item) => item.amount.fen),
      [1000000, 50000],
    );
    expect(
      result.incomeCategories.map((item) => item.iconKey),
      ['salary', ''],
    );
  });

  test('支出排行只排支出，金额从大到小，金额相同新的在前', () {
    final result = report([
      tx(id: 'c', type: TransactionType.expense, fen: 3000, at: DateTime(2026, 12, 5)),
      tx(id: 'a', type: TransactionType.expense, fen: 12000, at: DateTime(2026, 12, 1)),
      tx(id: 'b', type: TransactionType.expense, fen: 3000, at: DateTime(2026, 12, 10)),
      tx(id: 'r', type: TransactionType.refund, fen: 9999, at: DateTime(2026, 12, 2)),
      tx(id: 't', type: TransactionType.transfer, fen: 9999, at: DateTime(2026, 12, 2)),
      tx(id: 'i', type: TransactionType.income, fen: 9999, categoryId: 'salary', at: DateTime(2026, 12, 2)),
      tx(id: 'f', type: TransactionType.expense, fen: 9999, at: DateTime(2026, 12, 20)),
    ]);

    expect(result.expenseRanking.map((item) => item.id), ['a', 'b', 'c']);
  });

  test('每日支出：当月只算到今天，历史月份算整月', () {
    final transactions = [
      tx(id: '1', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 12, 3)),
      tx(id: '2', type: TransactionType.expense, fen: 2000, at: DateTime(2026, 12, 3)),
      tx(id: '3', type: TransactionType.refund, fen: 500, at: DateTime(2026, 12, 4)),
      tx(id: '4', type: TransactionType.expense, fen: 4000, at: DateTime(2026, 11, 30)),
    ];

    final current = report(transactions);
    expect(current.days, hasLength(18));
    expect(current.days.first.day, 1);
    expect(current.days.last.day, 18);
    expect(current.days[2].expense.fen, 3000);
    // 当天的退款照常冲减当天的支出。
    expect(current.days[3].expense.fen, -500);

    final november = report(transactions, month: DateTime(2026, 11));
    expect(november.days, hasLength(30));
    expect(november.days.first.expense.fen, 0);
    expect(november.days.last.expense.fen, 4000);

    expect(report(const [], month: DateTime(2026, 2)).days, hasLength(28));
    expect(report(const [], month: DateTime(2024, 2)).days, hasLength(29));
  });

  test('单日支出最高：金额相同取靠前的一天', () {
    final result = report([
      tx(id: '1', type: TransactionType.expense, fen: 5000, at: DateTime(2026, 12, 10)),
      tx(id: '2', type: TransactionType.expense, fen: 5000, at: DateTime(2026, 12, 3)),
      tx(id: '3', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 12, 11)),
    ]);

    expect(result.peakDay?.day, 3);
    expect(result.peakDay?.expense.fen, 5000);
  });

  test('日均：本月除以已过天数，历史月份除以当月天数', () {
    final transactions = [
      tx(id: '1', type: TransactionType.expense, fen: 3000, at: DateTime(2026, 12, 3)),
      tx(id: '2', type: TransactionType.expense, fen: 10000, at: DateTime(2026, 11, 10)),
    ];

    // 3000 / 18 = 166.67，四舍五入到分。
    expect(report(transactions).averageDayExpense.fen, 167);
    // 10000 / 30 = 333.33。
    expect(
      report(transactions, month: DateTime(2026, 11)).averageDayExpense.fen,
      333,
    );
    // 2500 / 18 = 138.89，进位。
    expect(
      report([
        tx(id: '3', type: TransactionType.expense, fen: 2500, at: DateTime(2026, 12, 3)),
      ]).averageDayExpense.fen,
      139,
    );
    // 15 / 30 正好是 0.5 分，进位。
    expect(
      report([
        tx(id: '4', type: TransactionType.expense, fen: 15, at: DateTime(2026, 11, 3)),
      ], month: DateTime(2026, 11)).averageDayExpense.fen,
      1,
    );
  });

  test('每天最大的三笔支出只算支出类型的账单', () {
    final result = report([
      tx(id: 'a', type: TransactionType.expense, fen: 100, at: DateTime(2026, 12, 5)),
      tx(id: 'b', type: TransactionType.expense, fen: 900, at: DateTime(2026, 12, 5)),
      tx(id: 'c', type: TransactionType.expense, fen: 500, at: DateTime(2026, 12, 5)),
      tx(id: 'd', type: TransactionType.expense, fen: 700, at: DateTime(2026, 12, 5)),
      tx(id: 'x', type: TransactionType.refund, fen: 2000, at: DateTime(2026, 12, 5)),
      tx(id: 'e', type: TransactionType.expense, fen: 100, at: DateTime(2026, 12, 6)),
    ]);

    final day = result.days[4];
    expect(day.day, 5);
    // 当天合计：100 + 900 + 500 + 700 − 2000。
    expect(day.expense.fen, 200);
    expect(day.topExpenses.map((item) => item.id), ['b', 'd', 'c']);
    expect(result.days[5].topExpenses.map((item) => item.id), ['e']);
    expect(result.days[6].topExpenses, isEmpty);
  });

  test('近六个月从旧到新，最后是本月，没有账的月份是 0', () {
    final result = report([
      tx(id: '1', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 7, 1)),
      tx(id: '2', type: TransactionType.expense, fen: 2000, at: DateTime(2026, 12, 2)),
      tx(id: '3', type: TransactionType.income, fen: 500, categoryId: 'salary', at: DateTime(2026, 10, 3)),
      // 六个月以外的月份不进对比。
      tx(id: '4', type: TransactionType.expense, fen: 300, at: DateTime(2026, 1, 4)),
    ]);

    expect(
      result.recentMonths.map((item) => '${item.year}-${item.month}'),
      ['2026-7', '2026-8', '2026-9', '2026-10', '2026-11', '2026-12'],
    );
    expect(result.recentMonths[0].expense.fen, 1000);
    expect(result.recentMonths[1].expense.fen, 0);
    expect(result.recentMonths[3].income.fen, 500);
    expect(result.recentMonths.last.expense.fen, 2000);
  });

  test('近六个月跨年时月份正确', () {
    final result = report(const [], month: DateTime(2026, 2));

    expect(
      result.recentMonths.map((item) => '${item.year}-${item.month}'),
      ['2025-9', '2025-10', '2025-11', '2025-12', '2026-1', '2026-2'],
    );
  });

  test('分类对比取本月支出最多的三个分类，各自和上月同分类比', () {
    final result = report([
      tx(id: '1', type: TransactionType.expense, fen: 300000, at: DateTime(2026, 12, 3)),
      tx(id: '2', type: TransactionType.expense, fen: 120000, categoryId: 'transport', at: DateTime(2026, 12, 4)),
      tx(id: '3', type: TransactionType.expense, fen: 50000, categoryId: 'housing', at: DateTime(2026, 12, 5)),
      tx(id: '4', type: TransactionType.expense, fen: 10000, categoryId: 'daily', at: DateTime(2026, 12, 6)),
      tx(id: '5', type: TransactionType.expense, fen: 200000, at: DateTime(2026, 11, 3)),
      tx(id: '6', type: TransactionType.expense, fen: 120000, categoryId: 'transport', at: DateTime(2026, 11, 4)),
      // 上月日用花得再多，本月没进前三就不对比。
      tx(id: '7', type: TransactionType.expense, fen: 999999, categoryId: 'daily', at: DateTime(2026, 11, 5)),
    ]);

    final items = result.categoryComparisons;
    expect(
      items.map((item) => item.current.categoryId),
      ['food', 'transport', 'housing'],
    );
    expect(items[0].current.amount.fen, 300000);
    expect(items[0].previousAmount.fen, 200000);
    expect(items[0].change.fen, 100000);
    expect(items[1].change.fen, 0);
    // 上月没有居住：按新增处理。
    expect(items[2].previousAmount.fen, 0);
    expect(items[2].change.fen, 50000);
  });

  test('本月不足三个分类时，对比有几个列几个', () {
    final result = report([
      tx(id: '1', type: TransactionType.expense, fen: 300000, at: DateTime(2026, 12, 3)),
      tx(id: '2', type: TransactionType.expense, fen: 120000, categoryId: 'transport', at: DateTime(2026, 12, 4)),
    ]);

    expect(
      result.categoryComparisons.map((item) => item.current.categoryName),
      ['餐饮', '交通'],
    );
  });

  test('空月份全是 0，不抛异常', () {
    final result = report(const []);

    expect(result.income.fen, 0);
    expect(result.expense.fen, 0);
    expect(result.balance.fen, 0);
    expect(result.previousBalance.fen, 0);
    expect(result.expenseCategories, isEmpty);
    expect(result.incomeCategories, isEmpty);
    expect(result.expenseRanking, isEmpty);
    expect(result.categoryComparisons, isEmpty);
    expect(result.peakDay, isNull);
    expect(result.averageDayExpense.fen, 0);
    expect(result.days, hasLength(18));
    expect(
      result.days.every(
        (day) => day.expense.fen == 0 && day.topExpenses.isEmpty,
      ),
      isTrue,
    );
    expect(result.recentMonths, hasLength(6));
    expect(
      result.recentMonths.every(
        (item) => item.income.fen == 0 && item.expense.fen == 0,
      ),
      isTrue,
    );
  });

  test('只有退款的月份：合计为负，分类和排行都不列出', () {
    final result = report([
      tx(id: '1', type: TransactionType.refund, fen: 500, at: DateTime(2026, 12, 3)),
    ]);

    expect(result.expense.fen, -500);
    expect(result.expenseCategories, isEmpty);
    expect(result.expenseRanking, isEmpty);
    expect(result.peakDay, isNull);
    expect(result.days[2].expense.fen, -500);
  });

  test('月份参数带日期时按月份算', () {
    final result = calculator.report(
      transactions: const [],
      categories: categories,
      month: DateTime(2026, 12, 15, 13),
      now: now,
    );

    expect(result.month, DateTime(2026, 12));
    expect(result.previousMonth.year, 2026);
    expect(result.previousMonth.month, 11);
  });
}
