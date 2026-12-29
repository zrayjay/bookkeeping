import '../entities/category.dart';
import '../entities/category_budget.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';

class CategoryBudgetCalculator {
  const CategoryBudgetCalculator();

  List<CategoryBudgetProgress> summarize({
    required List<Category> categories,
    required List<LedgerTransaction> transactions,
    required Map<String, int> budgets,
    required DateTime month,
  }) {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final spent = <String, int>{};
    for (final tx in transactions) {
      if (tx.occurredAt.isBefore(start) || !tx.occurredAt.isBefore(end)) continue;
      if (tx.type == TransactionType.expense) {
        spent[tx.categoryId] = (spent[tx.categoryId] ?? 0) + tx.amount.fen;
      } else if (tx.type == TransactionType.refund) {
        spent[tx.categoryId] = (spent[tx.categoryId] ?? 0) - tx.amount.fen;
      }
    }
    final expenseCategories = categories
        .where((item) => item.type == TransactionType.expense)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return [
      for (final category in expenseCategories)
        if ((budgets[category.id] ?? 0) > 0)
          CategoryBudgetProgress(
            categoryId: category.id,
            categoryName: category.name,
            budgetFen: budgets[category.id]!,
            spentFen: (spent[category.id] ?? 0) < 0 ? 0 : (spent[category.id] ?? 0),
          ),
    ];
  }
}
