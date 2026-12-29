import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/ledger/category_icon_keys.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/ports/category_budget_store.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/repositories/recurring_rule_repository.dart';

class SaveCategory {
  SaveCategory(this._repository, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final Uuid _uuid;

  Future<Result<Category>> call({
    String? id,
    required String name,
    required TransactionType type,
    String? iconKey,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '请填写分类名称'));
    }
    if (trimmed.length > 8) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类名称最多 8 个字'));
    }
    if (type != TransactionType.expense && type != TransactionType.income) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类只能是支出或收入'));
    }

    final categories = await _repository.listCategories();
    final duplicated = categories.any(
      (item) => item.type == type && item.name == trimmed && item.id != id,
    );
    if (duplicated) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '已有同名分类'));
    }

    final resolvedIcon = _resolveIconKey(
      iconKey,
      fallback: defaultIconKeyForCategory(id, income: type == TransactionType.income),
    );
    if (resolvedIcon == null) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '请选择分类图标'));
    }

    if (id == null) {
      final sortOrder = categories.isEmpty
          ? 1
          : categories.map((item) => item.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
      final created = Category(
        id: 'custom_${_uuid.v4()}',
        name: trimmed,
        type: type,
        sortOrder: sortOrder,
        iconKey: resolvedIcon,
      );
      await _repository.saveCategory(created);
      await AppLog.info('category', '新增分类 $trimmed');
      return Success(created);
    }

    final existing = categories.where((item) => item.id == id);
    if (existing.isEmpty) {
      return const Failure(AppFailure(FailureCode.notFound, '分类不存在'));
    }
    final current = existing.first;
    final updated = Category(
      id: current.id,
      name: trimmed,
      type: current.type,
      sortOrder: current.sortOrder,
      iconKey: iconKey == null
          ? (current.iconKey.isEmpty
              ? defaultIconKeyForCategory(current.id, income: current.type == TransactionType.income)
              : current.iconKey)
          : resolvedIcon,
    );
    await _repository.saveCategory(updated);
    await AppLog.info('category', '重命名分类 $trimmed');
    return Success(updated);
  }
}

class DeleteCategory {
  DeleteCategory(
    this._repository, {
    RecurringRuleRepository? recurringRules,
    CategoryBudgetStore? categoryBudgets,
  })  : _recurringRules = recurringRules,
        _categoryBudgets = categoryBudgets;

  final LedgerRepository _repository;
  final RecurringRuleRepository? _recurringRules;
  final CategoryBudgetStore? _categoryBudgets;

  Future<Result<void>> call(String id) async {
    final categories = await _repository.listCategories();
    final existing = categories.where((item) => item.id == id);
    if (existing.isEmpty) {
      return const Failure(AppFailure(FailureCode.notFound, '分类不存在'));
    }
    final current = existing.first;
    final sameType = categories.where((item) => item.type == current.type).toList();
    if (sameType.length <= 1) {
      return Failure(AppFailure(FailureCode.invalidCategory, '至少保留一个${current.type.label}分类'));
    }
    final replacement = _replacementFor(current, sameType);
    await _repository.deleteCategory(id, replacementId: replacement.id);
    await _recurringRules?.reassignCategory(id, replacement.id);
    final budgets = _categoryBudgets;
    if (budgets != null) {
      final currentBudgets = await budgets.load();
      if (currentBudgets.remove(id) != null) {
        await budgets.save(currentBudgets);
      }
    }
    await AppLog.info('category', '删除分类 ${current.name}');
    return const Success(null);
  }

  Category _replacementFor(Category current, List<Category> sameType) {
    final preferredId = current.type == TransactionType.income ? 'income_other' : 'other';
    for (final item in sameType) {
      if (item.id == preferredId && item.id != current.id) {
        return item;
      }
    }
    return sameType.firstWhere((item) => item.id != current.id);
  }
}

class ReorderCategories {
  ReorderCategories(this._repository);

  final LedgerRepository _repository;

  Future<Result<void>> call({
    required TransactionType type,
    required List<String> orderedIds,
  }) async {
    if (type != TransactionType.expense && type != TransactionType.income) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类只能是支出或收入'));
    }
    final categories = await _repository.listCategories();
    final sameType = categories.where((item) => item.type == type).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    if (orderedIds.length != sameType.length || orderedIds.toSet().length != orderedIds.length) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类排序无效'));
    }
    final byId = {for (final item in sameType) item.id: item};
    if (orderedIds.any((id) => !byId.containsKey(id))) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类排序无效'));
    }
    final slots = sameType.map((item) => item.sortOrder).toList();
    for (var i = 0; i < orderedIds.length; i++) {
      final item = byId[orderedIds[i]]!;
      if (item.sortOrder == slots[i]) continue;
      await _repository.saveCategory(
        Category(
          id: item.id,
          name: item.name,
          type: item.type,
          sortOrder: slots[i],
          iconKey: item.iconKey,
        ),
      );
    }
    return const Success(null);
  }
}

String? _resolveIconKey(String? iconKey, {required String fallback}) {
  final value = (iconKey ?? fallback).trim();
  if (value.isEmpty) return fallback;
  if (!isKnownCategoryIcon(value)) return null;
  return value;
}
