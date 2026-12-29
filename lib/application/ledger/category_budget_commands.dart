import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/money/money.dart';
import '../../core/result/result.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/ports/category_budget_store.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';

class SaveCategoryBudget {
  SaveCategoryBudget(this._store, this._ledger);

  final CategoryBudgetStore _store;
  final LedgerRepository _ledger;

  Future<Result<void>> call({
    required String categoryId,
    required String amountYuan,
  }) async {
    final categories = await _ledger.listCategories();
    final category = categories.where((item) => item.id == categoryId);
    if (category.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类不存在'));
    }
    if (category.first.type != TransactionType.expense) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类预算只用于支出分类'));
    }
    final trimmed = amountYuan.trim();
    final budgets = await _store.load();
    if (trimmed.isEmpty || trimmed == '0' || trimmed == '0.0' || trimmed == '0.00') {
      budgets.remove(categoryId);
      await _store.save(budgets);
      await AppLog.info('budget', '清除分类预算 ${category.first.name}');
      return const Success(null);
    }
    final amount = Money.parseYuan(trimmed);
    if (amount is Failure<Money>) return Failure(amount.failure);
    if (amount.requireValue.fen <= 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '预算必须大于 0'));
    }
    budgets[categoryId] = amount.requireValue.fen;
    await _store.save(budgets);
    await AppLog.info('budget', '设置分类预算 ${category.first.name}');
    return const Success(null);
  }
}

class DropCategoryBudget {
  DropCategoryBudget(this._store);

  final CategoryBudgetStore _store;

  Future<void> call(String categoryId) async {
    final budgets = await _store.load();
    if (!budgets.containsKey(categoryId)) return;
    budgets.remove(categoryId);
    await _store.save(budgets);
  }
}
