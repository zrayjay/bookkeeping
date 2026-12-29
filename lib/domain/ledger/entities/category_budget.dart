class CategoryBudgetProgress {
  const CategoryBudgetProgress({
    required this.categoryId,
    required this.categoryName,
    required this.budgetFen,
    required this.spentFen,
  });

  final String categoryId;
  final String categoryName;
  final int budgetFen;
  final int spentFen;

  int get remainingFen => budgetFen - spentFen;
  bool get overspent => budgetFen > 0 && spentFen > budgetFen;
  double get ratio => budgetFen <= 0 ? 0 : (spentFen / budgetFen).clamp(0.0, 1.0);
}
