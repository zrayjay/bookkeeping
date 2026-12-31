import '../../../core/money/money.dart';
import 'ledger_transaction.dart';
import 'period_bill.dart';

/// 月账单详情里一个分类的金额。
class ReportCategoryAmount {
  const ReportCategoryAmount({
    required this.categoryId,
    required this.categoryName,
    required this.iconKey,
    required this.amount,
  });

  final String categoryId;

  /// 分类已经删掉时是「未分类」。
  final String categoryName;
  final String iconKey;
  final Money amount;
}

/// 每天只留最大的几笔支出。
const dayTopExpenseCount = 3;

/// 月账单详情里一天的支出。
class ReportDayExpense {
  const ReportDayExpense({
    required this.day,
    required this.expense,
    required this.topExpenses,
  });

  /// 几号，从 1 开始。
  final int day;

  /// 当天支出，已经扣掉退款。
  final Money expense;

  /// 当天最大的 [dayTopExpenseCount] 笔支出，从大到小。只有支出类型的账单，退款不在里面。
  final List<LedgerTransaction> topExpenses;
}

/// 本月的一个支出分类，和上月同一个分类的对比。
class CategoryComparison {
  const CategoryComparison({
    required this.current,
    required this.previousAmount,
  });

  final ReportCategoryAmount current;

  /// 上个月同一个分类的支出；上月没有这个分类时是 0。
  final Money previousAmount;

  /// 本月比上月多了多少：正数是多了，负数是少了。
  Money get change => current.amount - previousAmount;
}

/// 月账单详情页要用的全部数据。
class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.income,
    required this.expense,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.expenseRanking,
    required this.days,
    required this.peakDay,
    required this.averageDayExpense,
    required this.recentMonths,
    required this.categoryComparisons,
  });

  /// 当月 1 号。
  final DateTime month;
  final Money income;
  final Money expense;

  /// 本月各支出分类，从大到小，只留大于 0 的。
  final List<ReportCategoryAmount> expenseCategories;

  /// 本月各收入分类，从大到小，只留大于 0 的。
  final List<ReportCategoryAmount> incomeCategories;

  /// 本月每一笔支出，金额从大到小。
  final List<LedgerTransaction> expenseRanking;

  /// 本月每一天的支出，从 1 号开始。当月只到今天，历史月份是整月。
  final List<ReportDayExpense> days;

  /// 支出最多的那一天；本月没有支出时是 null。
  final ReportDayExpense? peakDay;

  /// 日均支出。
  final Money averageDayExpense;

  /// 近六个月，从旧到新，最后一个是本月。
  final List<PeriodBill> recentMonths;

  /// 本月支出最多的 3 个分类，各自和上月同一个分类的对比。
  final List<CategoryComparison> categoryComparisons;

  Money get balance => income - expense;

  PeriodBill get previousMonth =>
      recentMonths[recentMonths.length - 2];

  Money get previousBalance => previousMonth.balance;
}
