import '../settings/budget_store.dart';

class InMemoryBudgetStore extends BudgetStore {
  int _fen = 0;

  @override
  Future<int> loadMonthlyFen() async => _fen;

  @override
  Future<void> saveMonthlyFen(int fen) async {
    if (fen < 0) {
      throw ArgumentError('预算不能为负数');
    }
    _fen = fen;
  }
}
