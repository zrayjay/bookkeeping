import '../../../core/money/money.dart';
import '../../../core/time/local_time.dart';
import '../entities/category.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';
import '../entities/monthly_report.dart';
import '../entities/period_bill.dart';

/// 月账单详情页要用的数据，扫一遍流水算出来。
///
/// 口径和首页、账单页一致：支出扣掉退款，转账不算收支，今天以后的账不算。
class MonthlyReportCalculator {
  const MonthlyReportCalculator();

  /// 近六个月：[month] 和它前面的 5 个月。
  static const monthCount = 6;

  MonthlyReport report({
    required List<LedgerTransaction> transactions,
    required List<Category> categories,
    required DateTime month,
    required DateTime now,
  }) {
    final target = DateTime(month.year, month.month);
    final previous = DateTime(target.year, target.month - 1);
    final countedDays = _countedDays(target, now);

    final months = [
      for (var back = monthCount - 1; back >= 0; back--)
        DateTime(target.year, target.month - back),
    ];
    final monthIndex = {
      for (var i = 0; i < months.length; i++) months[i]: i,
    };
    final incomeByMonth = List.filled(monthCount, 0);
    final expenseByMonth = List.filled(monthCount, 0);

    final incomeByCategory = <String, int>{};
    final expenseByCategory = <String, int>{};
    final previousExpenseByCategory = <String, int>{};
    final expenseByDay = List.filled(countedDays, 0);
    final expensesByDay = List.generate(
      countedDays,
      (_) => <LedgerTransaction>[],
    );
    final ranking = <LedgerTransaction>[];

    for (final tx in transactions) {
      final at = asLocalTime(tx.occurredAt);
      if (isAfterToday(at, now)) continue;
      final income = _incomeContribution(tx);
      final expense = _expenseContribution(tx);
      final key = DateTime(at.year, at.month);
      final index = monthIndex[key];
      if (index != null) {
        incomeByMonth[index] += income;
        expenseByMonth[index] += expense;
      }
      if (key == target) {
        if (income != 0) {
          incomeByCategory[tx.categoryId] =
              (incomeByCategory[tx.categoryId] ?? 0) + income;
        }
        if (expense != 0) {
          expenseByCategory[tx.categoryId] =
              (expenseByCategory[tx.categoryId] ?? 0) + expense;
        }
        expenseByDay[at.day - 1] += expense;
        if (tx.type == TransactionType.expense) {
          expensesByDay[at.day - 1].add(tx);
          ranking.add(tx);
        }
      } else if (key == previous && expense != 0) {
        previousExpenseByCategory[tx.categoryId] =
            (previousExpenseByCategory[tx.categoryId] ?? 0) + expense;
      }
    }

    final expenseCategories = _categoryAmounts(
      expenseByCategory,
      categories,
    );
    final days = [
      for (var day = 0; day < countedDays; day++)
        ReportDayExpense(
          day: day + 1,
          expense: Money.fromFen(expenseByDay[day]),
          topExpenses: _largest(expensesByDay[day]),
        ),
    ];
    // 金额相同取靠前的一天。
    ReportDayExpense? peak;
    for (final day in days) {
      if (day.expense.fen > 0 && (peak == null || day.expense.fen > peak.expense.fen)) {
        peak = day;
      }
    }

    return MonthlyReport(
      month: target,
      income: Money.fromFen(incomeByMonth.last),
      expense: Money.fromFen(expenseByMonth.last),
      expenseCategories: expenseCategories,
      incomeCategories: _categoryAmounts(incomeByCategory, categories),
      expenseRanking: _sorted(ranking),
      days: days,
      peakDay: peak,
      averageDayExpense: Money.fromFen(
        _roundedDiv(expenseByMonth.last, countedDays),
      ),
      recentMonths: [
        for (var i = 0; i < monthCount; i++)
          PeriodBill(
            year: months[i].year,
            month: months[i].month,
            income: Money.fromFen(incomeByMonth[i]),
            expense: Money.fromFen(expenseByMonth[i]),
          ),
      ],
      categoryComparisons: [
        for (final category in expenseCategories.take(3))
          CategoryComparison(
            current: category,
            previousAmount: Money.fromFen(
              previousExpenseByCategory[category.categoryId] ?? 0,
            ),
          ),
      ],
    );
  }

  /// 这个月算多少天：当月算到今天为止，历史月份算整月。
  int _countedDays(DateTime month, DateTime now) {
    if (month.year == now.year && month.month == now.month) return now.day;
    return DateTime(month.year, month.month + 1, 0).day;
  }

  List<ReportCategoryAmount> _categoryAmounts(
    Map<String, int> amounts,
    List<Category> categories,
  ) {
    final known = {for (final category in categories) category.id: category};
    final result = [
      for (final entry in amounts.entries)
        if (entry.value > 0)
          ReportCategoryAmount(
            categoryId: entry.key,
            categoryName: known[entry.key]?.name ?? '未分类',
            iconKey: known[entry.key]?.iconKey ?? '',
            amount: Money.fromFen(entry.value),
          ),
    ]..sort((a, b) {
      final byAmount = b.amount.fen.compareTo(a.amount.fen);
      if (byAmount != 0) return byAmount;
      // 金额相同按分类自己的排序；已经删掉的分类排在最后。
      final byOrder = _sortOrder(known[a.categoryId]).compareTo(
        _sortOrder(known[b.categoryId]),
      );
      if (byOrder != 0) return byOrder;
      return a.categoryId.compareTo(b.categoryId);
    });
    return result;
  }

  int _sortOrder(Category? category) => category?.sortOrder ?? 1 << 30;

  List<LedgerTransaction> _sorted(List<LedgerTransaction> items) {
    final result = List.of(items)..sort(_byAmount);
    return result;
  }

  List<LedgerTransaction> _largest(List<LedgerTransaction> items) =>
      _sorted(items).take(dayTopExpenseCount).toList();

  /// 排行：金额大的在前，金额相同新的在前。
  int _byAmount(LedgerTransaction a, LedgerTransaction b) {
    final byAmount = b.amount.fen.compareTo(a.amount.fen);
    if (byAmount != 0) return byAmount;
    final byTime = b.occurredAt.compareTo(a.occurredAt);
    if (byTime != 0) return byTime;
    return a.id.compareTo(b.id);
  }

  int _expenseContribution(LedgerTransaction tx) {
    switch (tx.type) {
      case TransactionType.expense:
        return tx.amount.fen;
      case TransactionType.refund:
        return -tx.amount.fen;
      case TransactionType.income:
      case TransactionType.transfer:
        return 0;
    }
  }

  int _incomeContribution(LedgerTransaction tx) {
    return tx.type == TransactionType.income ? tx.amount.fen : 0;
  }
}

/// [fen] 除以 [divisor]，四舍五入到分。全程整数，不经过 double。
int _roundedDiv(int fen, int divisor) {
  if (divisor <= 0) return 0;
  final value = fen.abs();
  final rounded = (value * 2 + divisor) ~/ (divisor * 2);
  return fen < 0 ? -rounded : rounded;
}
