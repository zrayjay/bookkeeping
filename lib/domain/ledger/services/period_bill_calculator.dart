import '../../../core/money/money.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';
import '../entities/period_bill.dart';

class PeriodBillCalculator {
  const PeriodBillCalculator();

  static const minYear = 2020;

  MonthlyBillSummary monthly({
    required List<LedgerTransaction> transactions,
    required int year,
    required DateTime now,
  }) {
    final resolvedYear = _clampYear(year, now);
    final lastMonth = _lastMonth(resolvedYear, now);
    final months = <PeriodBill>[
      for (var month = lastMonth; month >= 1; month--)
        _monthBill(transactions, resolvedYear, month),
    ];
    return MonthlyBillSummary(
      year: resolvedYear,
      income: _sum(months, income: true),
      expense: _sum(months, income: false),
      months: months,
    );
  }

  AnnualBillSummary annual({
    required List<LedgerTransaction> transactions,
    required DateTime now,
  }) {
    final visibleYears = _visibleAnnualYears(transactions, now);
    final years = <PeriodBill>[
      for (var year = now.year; year >= minYear; year--)
        if (visibleYears.contains(year)) _yearBill(transactions, year, now),
    ];
    return AnnualBillSummary(
      income: _sum(years, income: true),
      expense: _sum(years, income: false),
      years: years,
    );
  }

  Set<int> _visibleAnnualYears(
    List<LedgerTransaction> transactions,
    DateTime now,
  ) {
    final years = <int>{now.year};
    for (final tx in transactions) {
      final year = tx.occurredAt.year;
      if (year < minYear || year > now.year) continue;
      if (year == now.year && tx.occurredAt.month > now.month) continue;
      years.add(year);
    }
    return years;
  }

  PeriodBill _yearBill(
    List<LedgerTransaction> transactions,
    int year,
    DateTime now,
  ) {
    final lastMonth = _lastMonth(year, now);
    var incomeFen = 0;
    var expenseFen = 0;
    for (var month = 1; month <= lastMonth; month++) {
      final bill = _monthBill(transactions, year, month);
      incomeFen += bill.income.fen;
      expenseFen += bill.expense.fen;
    }
    return PeriodBill(
      year: year,
      income: Money.fromFen(incomeFen),
      expense: Money.fromFen(expenseFen),
    );
  }

  PeriodBill _monthBill(
    List<LedgerTransaction> transactions,
    int year,
    int month,
  ) {
    var incomeFen = 0;
    var expenseFen = 0;
    for (final tx in transactions) {
      if (tx.occurredAt.year != year || tx.occurredAt.month != month) {
        continue;
      }
      incomeFen += _incomeContribution(tx);
      expenseFen += _expenseContribution(tx);
    }
    return PeriodBill(
      year: year,
      month: month,
      income: Money.fromFen(incomeFen),
      expense: Money.fromFen(expenseFen),
    );
  }

  Money _sum(List<PeriodBill> items, {required bool income}) {
    var fen = 0;
    for (final item in items) {
      fen += income ? item.income.fen : item.expense.fen;
    }
    return Money.fromFen(fen);
  }

  int _clampYear(int year, DateTime now) {
    if (year < minYear) return minYear;
    if (year > now.year) return now.year;
    return year;
  }

  int _lastMonth(int year, DateTime now) => year == now.year ? now.month : 12;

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
