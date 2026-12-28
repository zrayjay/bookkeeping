import '../../../core/money/money.dart';
import '../entities/category.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';
import '../entities/transaction_query.dart';

class TransactionQueryMatcher {
  const TransactionQueryMatcher();

  TransactionQueryResult apply({
    required List<LedgerTransaction> transactions,
    required List<Category> categories,
    required TransactionQuery query,
    required DateTime now,
  }) {
    final categoryNames = {for (final category in categories) category.id: category.name};
    final bounds = _bounds(query, now);
    final keyword = query.keyword.trim().toLowerCase();
    final keywordAmount = _keywordAmountFen(query.keyword);

    final items = [
      for (final tx in transactions)
        if (_matches(
          tx: tx,
          query: query,
          bounds: bounds,
          keyword: keyword,
          keywordAmount: keywordAmount,
          categoryName: categoryNames[tx.categoryId] ?? '',
        ))
          tx,
    ]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    var incomeFen = 0;
    var expenseFen = 0;
    for (final tx in items) {
      if (tx.type == TransactionType.income) {
        incomeFen += tx.amount.fen;
      } else if (tx.type == TransactionType.expense) {
        expenseFen += tx.amount.fen;
      } else if (tx.type == TransactionType.refund) {
        expenseFen -= tx.amount.fen;
      }
    }

    return TransactionQueryResult(
      items: items,
      income: Money.fromFen(incomeFen),
      expense: Money.fromFen(expenseFen),
    );
  }

  ({DateTime? from, DateTime? to}) _bounds(TransactionQuery query, DateTime now) {
    switch (query.timeScope) {
      case TransactionTimeScope.all:
        return (
          from: DateTime(transactionQueryEarliest, 1, 1),
          to: DateTime(now.year, now.month, now.day).add(const Duration(days: 1)),
        );
      case TransactionTimeScope.month:
        final month = query.month ?? DateTime(now.year, now.month);
        return (
          from: DateTime(month.year, month.month, 1),
          to: DateTime(month.year, month.month + 1, 1),
        );
      case TransactionTimeScope.custom:
        final from = query.from == null
            ? DateTime(transactionQueryEarliest, 1, 1)
            : DateTime(query.from!.year, query.from!.month, query.from!.day);
        final end = query.to ?? DateTime(now.year, now.month, now.day);
        return (
          from: from,
          to: DateTime(end.year, end.month, end.day).add(const Duration(days: 1)),
        );
    }
  }

  bool _matches({
    required LedgerTransaction tx,
    required TransactionQuery query,
    required ({DateTime? from, DateTime? to}) bounds,
    required String keyword,
    required int? keywordAmount,
    required String categoryName,
  }) {
    if (bounds.from != null && tx.occurredAt.isBefore(bounds.from!)) return false;
    if (bounds.to != null && !tx.occurredAt.isBefore(bounds.to!)) return false;
    if (query.type != null && tx.type != query.type) return false;
    if (query.categoryId != null &&
        query.categoryId!.isNotEmpty &&
        tx.categoryId != query.categoryId) {
      return false;
    }
    if (query.accountId != null && query.accountId!.isNotEmpty) {
      final hit = tx.accountId == query.accountId || tx.counterAccountId == query.accountId;
      if (!hit) return false;
    }
    if (query.source != null && tx.source != query.source) return false;
    if (query.minFen != null && tx.amount.fen < query.minFen!) return false;
    if (query.maxFen != null && tx.amount.fen > query.maxFen!) return false;
    if (query.importBatchId != null &&
        query.importBatchId!.isNotEmpty &&
        tx.importBatchId != query.importBatchId) {
      return false;
    }
    if (keyword.isEmpty) return true;
    if (tx.merchant.toLowerCase().contains(keyword)) return true;
    if (tx.note.toLowerCase().contains(keyword)) return true;
    if (categoryName.toLowerCase().contains(keyword)) return true;
    if (keywordAmount != null && tx.amount.fen == keywordAmount) return true;
    return _amountKeywordMatches(
      query.keyword.trim(),
      tx.amount.formatYuan(withSymbol: false),
    );
  }

  bool _amountKeywordMatches(String keyword, String yuan) {
    if (!RegExp(r'^\d+(\.\d{0,2})?$').hasMatch(keyword)) return false;
    return yuan == keyword || yuan.startsWith(keyword);
  }

  int? _keywordAmountFen(String raw) {
    final parsed = Money.parseYuan(raw);
    if (parsed.isFailure) return null;
    return parsed.requireValue.fen.abs();
  }
}
