import '../../../core/money/money.dart';

class CategorySpend {
  const CategorySpend({
    required this.categoryId,
    required this.categoryName,
    required this.amount,
  });

  final String categoryId;
  final String categoryName;
  final Money amount;
}

class LedgerSummary {
  const LedgerSummary({
    required this.month,
    required this.todayExpense,
    required this.todayIncome,
    required this.monthExpense,
    required this.monthIncome,
    required this.monthCategorySpend,
  });

  final DateTime month;
  final Money todayExpense;
  final Money todayIncome;
  final Money monthExpense;
  final Money monthIncome;
  final List<CategorySpend> monthCategorySpend;

  Money get todayBalance => todayIncome - todayExpense;
  Money get monthBalance => monthIncome - monthExpense;
}
