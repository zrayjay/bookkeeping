import '../../../core/money/money.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';

class LedgerBatchSummary {
  const LedgerBatchSummary({
    required this.count,
    required this.income,
    required this.expense,
    required this.transferCount,
  });

  final int count;
  final Money income;
  final Money expense;
  final int transferCount;
}

class LedgerBatchSummarizer {
  const LedgerBatchSummarizer();

  LedgerBatchSummary summarize(List<LedgerTransaction> items) {
    var incomeFen = 0;
    var expenseFen = 0;
    var transferCount = 0;
    for (final tx in items) {
      switch (tx.type) {
        case TransactionType.income:
          incomeFen += tx.amount.fen;
        case TransactionType.expense:
          expenseFen += tx.amount.fen;
        case TransactionType.refund:
          expenseFen -= tx.amount.fen;
        case TransactionType.transfer:
          transferCount += 1;
      }
    }
    return LedgerBatchSummary(
      count: items.length,
      income: Money.fromFen(incomeFen),
      expense: Money.fromFen(expenseFen),
      transferCount: transferCount,
    );
  }
}
