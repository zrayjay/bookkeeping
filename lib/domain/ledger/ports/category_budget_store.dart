abstract class CategoryBudgetStore {
  Future<Map<String, int>> load();
  Future<void> save(Map<String, int> budgets);
}
