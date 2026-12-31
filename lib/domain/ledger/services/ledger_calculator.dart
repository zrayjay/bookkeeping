import '../../../core/money/money.dart';
import '../../../core/time/local_time.dart';
import '../entities/category.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_summary.dart';
import '../entities/ledger_transaction.dart';

class LedgerCalculator {
  const LedgerCalculator();

  /// 本月的合计和分类占比。
  ///
  /// 今天以后的账目不算：时钟往回拨之后账本里可能留下这样的账，它们还没有
  /// 发生。今天之内的账照常算。
  LedgerSummary summarize({
    required List<LedgerTransaction> transactions,
    required List<Category> categories,
    required DateTime now,
    DateTime? selectedMonth,
  }) {
    final selected = selectedMonth ?? now;
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrow = todayStart.add(const Duration(days: 1));
    final monthStart = DateTime(selected.year, selected.month);
    final nextMonth = DateTime(selected.year, selected.month + 1);
    final counted = [
      for (final tx in transactions)
        if (!isAfterToday(tx.occurredAt, now)) tx,
    ];

    final today = _sumRange(counted, todayStart, tomorrow);
    final month = _sumRange(counted, monthStart, nextMonth);
    final categoryMap = {for (final category in categories) category.id: category.name};
    final spendByCategory = <String, int>{};

    for (final tx in counted) {
      if (tx.occurredAt.isBefore(monthStart) || !tx.occurredAt.isBefore(nextMonth)) {
        continue;
      }
      final signed = _expenseContribution(tx);
      if (signed == 0) {
        continue;
      }
      spendByCategory[tx.categoryId] = (spendByCategory[tx.categoryId] ?? 0) + signed;
    }

    final monthCategorySpend = spendByCategory.entries
        .map(
          (entry) => CategorySpend(
            categoryId: entry.key,
            categoryName: categoryMap[entry.key] ?? '未分类',
            amount: Money.fromFen(entry.value),
          ),
        )
        .where((item) => item.amount.fen > 0)
        .toList()
      ..sort((a, b) => b.amount.fen.compareTo(a.amount.fen));

    return LedgerSummary(
      month: DateTime(selected.year, selected.month),
      todayExpense: today.expense,
      todayIncome: today.income,
      monthExpense: month.expense,
      monthIncome: month.income,
      monthCategorySpend: monthCategorySpend,
    );
  }

  ({Money expense, Money income}) _sumRange(
    List<LedgerTransaction> transactions,
    DateTime from,
    DateTime to,
  ) {
    var expenseFen = 0;
    var incomeFen = 0;
    for (final tx in transactions) {
      if (tx.occurredAt.isBefore(from) || !tx.occurredAt.isBefore(to)) {
        continue;
      }
      expenseFen += _expenseContribution(tx);
      incomeFen += _incomeContribution(tx);
    }
    return (expense: Money.fromFen(expenseFen), income: Money.fromFen(incomeFen));
  }

  int _expenseContribution(LedgerTransaction tx) {
    switch (tx.type) {
      case TransactionType.expense:
        return tx.amount.fen;
      case TransactionType.refund:
        return -tx.amount.fen;
      case TransactionType.income:
      case TransactionType.transfer:
        return 0;
    }
  }

  int _incomeContribution(LedgerTransaction tx) {
    switch (tx.type) {
      case TransactionType.income:
        return tx.amount.fen;
      case TransactionType.expense:
      case TransactionType.refund:
      case TransactionType.transfer:
        return 0;
    }
  }
}
