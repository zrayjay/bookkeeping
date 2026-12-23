import 'package:shared_preferences/shared_preferences.dart';

class BudgetStore {
  static const _key = 'monthly_budget_fen';

  Future<int> loadMonthlyFen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_key) ?? 0;
  }

  Future<void> saveMonthlyFen(int fen) async {
    final prefs = await SharedPreferences.getInstance();
    if (fen < 0) {
      throw ArgumentError('预算不能为负数');
    }
    await prefs.setInt(_key, fen);
  }
}
