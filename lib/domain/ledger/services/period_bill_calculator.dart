import '../../../core/money/money.dart';
import '../../../core/time/local_time.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';
import '../entities/period_bill.dart';
import 'week_periods.dart';

class PeriodBillCalculator {
  const PeriodBillCalculator();

  MonthlyBillSummary monthly({
    required List<LedgerTransaction> transactions,
    required int year,
    required DateTime now,
  }) {
    final resolvedYear = _clampYear(year, now);
    final lastMonth = _lastMonth(resolvedYear, now);
    final months = <PeriodBill>[
      for (var month = lastMonth; month >= 1; month--)
        _monthBill(transactions, resolvedYear, month, now),
    ];
    return MonthlyBillSummary(
      year: resolvedYear,
      income: _sum(months, income: true),
      expense: _sum(months, income: false),
      months: months,
    );
  }

  /// 年账单只列出有数据的年份和今年，没有数据的年份不出现。
  ///
  /// 日期没有下限：补录的旧账所在的年份一样会列出来。
  AnnualBillSummary annual({
    required List<LedgerTransaction> transactions,
    required DateTime now,
  }) {
    final years = [
      for (final year in ledgerYears(transactions, now))
        _yearBill(transactions, year, now),
    ];
    return AnnualBillSummary(
      income: _sum(years, income: true),
      expense: _sum(years, income: false),
      years: years,
    );
  }

  /// 有账目的年份，加上今年，从新到旧排列。
  ///
  /// 今年只算到本月为止；今年往后的账目不算数。
  List<int> ledgerYears(List<LedgerTransaction> transactions, DateTime now) {
    final years = <int>{now.year};
    for (final tx in transactions) {
      final year = tx.occurredAt.year;
      if (year > now.year) continue;
      if (year == now.year && tx.occurredAt.month > now.month) continue;
      years.add(year);
    }
    return years.toList()..sort((a, b) => b.compareTo(a));
  }

  /// 最早能选到的月份：第一笔账所在的月份；没有账时就是本月。
  ///
  /// 日期没有固定的下限，可选范围跟着账目走。本月以后的账目不算。
  DateTime earliestSelectableMonth(
    List<LedgerTransaction> transactions,
    DateTime now,
  ) {
    final current = DateTime(now.year, now.month);
    DateTime? earliest;
    for (final tx in transactions) {
      final month = DateTime(tx.occurredAt.year, tx.occurredAt.month);
      if (month.isAfter(current)) continue;
      if (earliest == null || month.isBefore(earliest)) earliest = month;
    }
    return earliest ?? current;
  }

  /// 比第一笔账还早的年份不能选；今年之后的年份也不能选。
  ///
  /// 年范围的左右箭头在「有账的年份 + 今年」之间跳：中间没有账的年份
  /// 直接跳过，所以 2026 的上一年可能是 2024。
  int? neighbourYear(
    int year,
    int delta, {
    required List<LedgerTransaction> transactions,
    required DateTime now,
  }) {
    final years = ledgerYears(transactions, now);
    final index = years.indexOf(year);
    // 当前年份不在列表里时，从离它最近的有账年份出发。
    final from = index < 0 ? 0 : index;
    final next = from + (delta > 0 ? -1 : 1);
    if (next < 0 || next >= years.length) return null;
    return years[next];
  }

  /// [month] 的上一个月（-1）或下一个月（+1）；到头时是 null。
  ///
  /// 月没有写死的下限：最早到第一笔账所在的月份，最晚到本月。
  DateTime? neighbourMonth(
    DateTime month,
    int delta, {
    required List<LedgerTransaction> transactions,
    required DateTime now,
  }) {
    if (delta == 0) return month;
    final current = DateTime(now.year, now.month);
    final earliest = earliestSelectableMonth(transactions, now);
    final floor = earliest.isAfter(current) ? current : earliest;
    final target = DateTime(month.year, month.month + delta);
    if (target.isBefore(floor)) return null;
    if (target.isAfter(current)) return null;
    return target;
  }

  /// 最早能选到的周：第一笔账所在的那一周；没有账时就是本周。
  ///
  /// 和 [earliestSelectableMonth] 是同一条规则，只是粒度是周。本周以后的账目不算。
  WeekSpan earliestSelectableWeek(
    List<LedgerTransaction> transactions,
    DateTime now,
  ) {
    final current = currentWeek(now);
    WeekSpan? earliest;
    for (final tx in transactions) {
      if (tx.occurredAt.isAfter(now)) continue;
      final week = weekOf(tx.occurredAt);
      if (earliest == null || week.start.isBefore(earliest.start)) earliest = week;
    }
    return earliest ?? current;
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
      final bill = _monthBill(transactions, year, month, now);
      incomeFen += bill.income.fen;
      expenseFen += bill.expense.fen;
    }
    return PeriodBill(
      year: year,
      income: Money.fromFen(incomeFen),
      expense: Money.fromFen(expenseFen),
    );
  }

  /// [year] 年 [month] 月的合计。今天以后的账目不算：时钟往回拨之后账本里
  /// 可能留下这样的账，它们还没有发生，和首页的本月合计口径一致。
  PeriodBill _monthBill(
    List<LedgerTransaction> transactions,
    int year,
    int month,
    DateTime now,
  ) {
    var incomeFen = 0;
    var expenseFen = 0;
    for (final tx in transactions) {
      if (tx.occurredAt.year != year || tx.occurredAt.month != month) {
        continue;
      }
      if (isAfterToday(tx.occurredAt, now)) {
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

  // 年份没有下限，只限制不能超过今年。
  int _clampYear(int year, DateTime now) {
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
