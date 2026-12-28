import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';

class PaymentMethodAssignmentPolicy {
  const PaymentMethodAssignmentPolicy();

  bool canReaccount(LedgerTransaction tx) => tx.type != TransactionType.transfer;

  List<LedgerTransaction> changeable(List<LedgerTransaction> items) {
    return [for (final tx in items) if (canReaccount(tx)) tx];
  }

  int transferCount(List<LedgerTransaction> items) {
    return items.where((tx) => tx.type == TransactionType.transfer).length;
  }
}
