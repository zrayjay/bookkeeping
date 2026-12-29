import '../../domain/ledger/ports/category_budget_store.dart';

class InMemoryCategoryBudgetStore implements CategoryBudgetStore {
  Map<String, int> _budgets = {};

  @override
  Future<Map<String, int>> load() async => Map.of(_budgets);

  @override
  Future<void> save(Map<String, int> budgets) async {
    _budgets = {
      for (final entry in budgets.entries)
        if (entry.key.trim().isNotEmpty && entry.value > 0) entry.key: entry.value,
    };
  }
}
