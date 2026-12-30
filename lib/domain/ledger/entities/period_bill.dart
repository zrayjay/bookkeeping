import '../../../core/money/money.dart';

class PeriodBill {
  const PeriodBill({
    required this.year,
    required this.income,
    required this.expense,
    this.month,
  });

  final int year;
  final int? month;
  final Money income;
  final Money expense;

  Money get balance => income - expense;
}

class MonthlyBillSummary {
  const MonthlyBillSummary({
    required this.year,
    required this.income,
    required this.expense,
    required this.months,
  });

  final int year;
  final Money income;
  final Money expense;
  final List<PeriodBill> months;

  Money get balance => income - expense;
}

class AnnualBillSummary {
  const AnnualBillSummary({
    required this.income,
    required this.expense,
    required this.years,
  });

  final Money income;
  final Money expense;
  final List<PeriodBill> years;

  Money get balance => income - expense;
}
