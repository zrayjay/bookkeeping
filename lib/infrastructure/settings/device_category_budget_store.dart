import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/ledger/ports/category_budget_store.dart';

class DeviceCategoryBudgetStore implements CategoryBudgetStore {
  static const _key = 'category_budgets_json';

  @override
  Future<Map<String, int>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.trim().isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    final budgets = <String, int>{};
    decoded.forEach((key, value) {
      final id = '$key'.trim();
      final fen = value is int ? value : int.tryParse('$value');
      if (id.isEmpty || fen == null || fen <= 0) return;
      budgets[id] = fen;
    });
    return budgets;
  }

  @override
  Future<void> save(Map<String, int> budgets) async {
    final prefs = await SharedPreferences.getInstance();
    final cleaned = <String, int>{
      for (final entry in budgets.entries)
        if (entry.key.trim().isNotEmpty && entry.value > 0) entry.key: entry.value,
    };
    await prefs.setString(_key, jsonEncode(cleaned));
  }
}
