import '../../core/money/money.dart';
import '../../core/time/clock.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';

class LedgerChatAnalysis {
  LedgerChatAnalysis(this._repository, this._clock);

  static const minYear = 2020;

  final LedgerRepository _repository;
  final Clock _clock;

  Future<ChatAnalysisResult> yearTrend({int? year}) async {
    final now = _clock.now();
    final resolved = _requireYear(year, now);
    final lastMonth = _lastMonth(resolved, now);
    final transactions = await _repository.listTransactions();
    final points = <ChatTrendPoint>[
      for (var month = 1; month <= lastMonth; month++)
        ChatTrendPoint(
          label: '$month月',
          income: Money.fromFen(_sumIncome(transactions, resolved, month)),
          expense: Money.fromFen(_sumExpense(transactions, resolved, month)),
        ),
    ];
    return ChatAnalysisResult(title: '$resolved年趋势', trend: points);
  }

  Future<ChatAnalysisResult> categoryShare({
    required String period,
    DateTime? month,
    int? year,
    TransactionType type = TransactionType.expense,
  }) async {
    final now = _clock.now();
    final range = _shareRange(period: period, month: month, year: year, now: now);
    final transactions = await _repository.listTransactions();
    final categories = await _repository.listCategories();
    final names = {for (final item in categories) item.id: item.name};
    final spend = <String, int>{};
    for (final tx in transactions) {
      if (tx.occurredAt.isBefore(range.$1) || !tx.occurredAt.isBefore(range.$2)) {
        continue;
      }
      final value = _signed(tx, type);
      if (value == 0) continue;
      spend[tx.categoryId] = (spend[tx.categoryId] ?? 0) + value;
    }
    final positive = spend.entries.where((entry) => entry.value > 0).toList();
    final shareTotal = positive.fold<int>(0, (sum, entry) => sum + entry.value);
    final shares = positive
        .map(
          (entry) => ChatShareItem(
            categoryName: names[entry.key] ?? '未分类',
            amount: Money.fromFen(entry.value),
            percent: sharePercent(entry.value, shareTotal),
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.fen.compareTo(a.amount.fen));
    return ChatAnalysisResult(
      title: '${range.$3}${type == TransactionType.income ? '收入' : '支出'}分类占比',
      shares: shares,
      total: Money.fromFen(shareTotal),
    );
  }

  Future<ChatAnnualBillResult> annualBills({int? year}) async {
    final now = _clock.now();
    final resolved = _requireYear(year, now);
    final lastMonth = _lastMonth(resolved, now);
    final transactions = await _repository.listTransactions();
    final months = <ChatAnnualMonth>[
      for (var month = 1; month <= lastMonth; month++)
        ChatAnnualMonth(
          month: month,
          income: Money.fromFen(_sumIncome(transactions, resolved, month)),
          expense: Money.fromFen(_sumExpense(transactions, resolved, month)),
          balance: Money.fromFen(
            _sumIncome(transactions, resolved, month) - _sumExpense(transactions, resolved, month),
          ),
        ),
    ];
    var incomeFen = 0;
    var expenseFen = 0;
    for (final item in months) {
      incomeFen += item.income.fen;
      expenseFen += item.expense.fen;
    }
    return ChatAnnualBillResult(
      year: resolved,
      income: Money.fromFen(incomeFen),
      expense: Money.fromFen(expenseFen),
      balance: Money.fromFen(incomeFen - expenseFen),
      months: months,
    );
  }

  int _requireYear(int? year, DateTime now) {
    final resolved = year ?? now.year;
    if (resolved < minYear || resolved > now.year) {
      throw ArgumentError('年份只能是 $minYear 到 ${now.year}');
    }
    return resolved;
  }

  DateTime _requireMonth(DateTime? month, DateTime now) {
    final selected = month ?? DateTime(now.year, now.month);
    if (selected.year < minYear ||
        selected.year > now.year ||
        (selected.year == now.year && selected.month > now.month)) {
      throw ArgumentError('月份不能超过当前月，也不能早于 $minYear 年');
    }
    return DateTime(selected.year, selected.month);
  }

  int _lastMonth(int year, DateTime now) => year == now.year ? now.month : 12;

  (DateTime, DateTime, String) _shareRange({
    required String period,
    DateTime? month,
    int? year,
    required DateTime now,
  }) {
    switch (period) {
      case 'week':
        final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
        return (start, DateTime(now.year, now.month, now.day).add(const Duration(days: 1)), '近7天');
      case 'year':
        final resolved = _requireYear(year ?? month?.year, now);
        final lastMonth = _lastMonth(resolved, now);
        return (DateTime(resolved), DateTime(resolved, lastMonth + 1), '$resolved年');
      default:
        final selected = _requireMonth(month, now);
        return (
          DateTime(selected.year, selected.month),
          DateTime(selected.year, selected.month + 1),
          '${selected.year}年${selected.month}月',
        );
    }
  }

  int _sumIncome(List<LedgerTransaction> transactions, int year, int month) {
    var fen = 0;
    for (final tx in transactions) {
      if (tx.occurredAt.year == year && tx.occurredAt.month == month && tx.type == TransactionType.income) {
        fen += tx.amount.fen;
      }
    }
    return fen;
  }

  int _sumExpense(List<LedgerTransaction> transactions, int year, int month) {
    var fen = 0;
    for (final tx in transactions) {
      if (tx.occurredAt.year != year || tx.occurredAt.month != month) continue;
      fen += _signed(tx, TransactionType.expense);
    }
    return fen;
  }

  int _signed(LedgerTransaction tx, TransactionType type) {
    if (type == TransactionType.income) {
      return tx.type == TransactionType.income ? tx.amount.fen : 0;
    }
    if (tx.type == TransactionType.expense) return tx.amount.fen;
    if (tx.type == TransactionType.refund) return -tx.amount.fen;
    return 0;
  }
}

String sharePercent(int fen, int totalFen) {
  if (totalFen <= 0) return '0.0%';
  final percent = (fen * 100 / totalFen).clamp(0.0, 100.0);
  if (fen > 0 && percent < 0.05) return '<0.1%';
  return '${percent.toStringAsFixed(1)}%';
}
