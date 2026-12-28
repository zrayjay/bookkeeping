import '../../../core/error/app_failure.dart';
import '../entities/category.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';
import '../entities/transaction_query.dart';

class CategoryAssignmentPolicy {
  const CategoryAssignmentPolicy();

  AppFailure? validate({
    required List<LedgerTransaction> items,
    required Category category,
  }) {
    if (items.isEmpty) {
      return const AppFailure(FailureCode.invalidEntry, '请先选择账单');
    }
    final hasIncome = items.any((tx) => isIncomeSide(tx.type));
    final hasExpenseSide = items.any((tx) => !isIncomeSide(tx.type));
    if (hasIncome && hasExpenseSide) {
      return const AppFailure(FailureCode.invalidCategory, '收入和支出要分开改');
    }
    final expected = hasIncome ? TransactionType.income : TransactionType.expense;
    if (category.type != expected) {
      return const AppFailure(FailureCode.invalidCategory, '分类和收支类型不一致');
    }
    return null;
  }

  TransactionType? expectedType(List<LedgerTransaction> items) {
    if (items.isEmpty) return null;
    final hasIncome = items.any((tx) => isIncomeSide(tx.type));
    final hasExpenseSide = items.any((tx) => !isIncomeSide(tx.type));
    if (hasIncome && hasExpenseSide) return null;
    return hasIncome ? TransactionType.income : TransactionType.expense;
  }
}
