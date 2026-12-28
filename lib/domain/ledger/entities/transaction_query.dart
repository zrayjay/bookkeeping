import '../../../core/money/money.dart';
import 'ledger_enums.dart';
import 'ledger_transaction.dart';

enum TransactionTimeScope { month, all, custom }

class TransactionQuery {
  const TransactionQuery({
    this.keyword = '',
    this.timeScope = TransactionTimeScope.month,
    this.month,
    this.from,
    this.to,
    this.type,
    this.categoryId,
    this.accountId,
    this.source,
    this.minFen,
    this.maxFen,
    this.importBatchId,
  });

  final String keyword;
  final TransactionTimeScope timeScope;
  final DateTime? month;
  final DateTime? from;
  final DateTime? to;
  final TransactionType? type;
  final String? categoryId;
  final String? accountId;
  final EntrySource? source;
  final int? minFen;
  final int? maxFen;
  final String? importBatchId;

  bool get hasFilter {
    return keyword.trim().isNotEmpty ||
        timeScope != TransactionTimeScope.month ||
        type != null ||
        (categoryId != null && categoryId!.isNotEmpty) ||
        (accountId != null && accountId!.isNotEmpty) ||
        source != null ||
        minFen != null ||
        maxFen != null ||
        (importBatchId != null && importBatchId!.isNotEmpty);
  }

  TransactionQuery copyWith({
    String? keyword,
    TransactionTimeScope? timeScope,
    DateTime? month,
    Object? from = _unset,
    Object? to = _unset,
    Object? type = _unset,
    Object? categoryId = _unset,
    Object? accountId = _unset,
    Object? source = _unset,
    Object? minFen = _unset,
    Object? maxFen = _unset,
    Object? importBatchId = _unset,
  }) {
    return TransactionQuery(
      keyword: keyword ?? this.keyword,
      timeScope: timeScope ?? this.timeScope,
      month: month ?? this.month,
      from: identical(from, _unset) ? this.from : from as DateTime?,
      to: identical(to, _unset) ? this.to : to as DateTime?,
      type: identical(type, _unset) ? this.type : type as TransactionType?,
      categoryId: identical(categoryId, _unset) ? this.categoryId : categoryId as String?,
      accountId: identical(accountId, _unset) ? this.accountId : accountId as String?,
      source: identical(source, _unset) ? this.source : source as EntrySource?,
      minFen: identical(minFen, _unset) ? this.minFen : minFen as int?,
      maxFen: identical(maxFen, _unset) ? this.maxFen : maxFen as int?,
      importBatchId: identical(importBatchId, _unset) ? this.importBatchId : importBatchId as String?,
    );
  }
}

class TransactionQueryResult {
  const TransactionQueryResult({
    required this.items,
    required this.income,
    required this.expense,
  });

  final List<LedgerTransaction> items;
  final Money income;
  final Money expense;

  int get count => items.length;
}

const Object _unset = Object();

TransactionType categoryTypeFor(TransactionType type) {
  return type == TransactionType.income ? TransactionType.income : TransactionType.expense;
}

bool isIncomeSide(TransactionType type) => type == TransactionType.income;

const transactionQueryEarliest = 2020;
