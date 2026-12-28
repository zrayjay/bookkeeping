import '../../../core/money/money.dart';
import 'ledger_enums.dart';

class LedgerTransaction {
  const LedgerTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.occurredAt,
    required this.accountId,
    required this.categoryId,
    required this.merchant,
    required this.note,
    required this.source,
    required this.fingerprint,
    required this.createdAt,
    required this.updatedAt,
    this.counterAccountId,
    this.importBatchId,
  });

  final String id;
  final TransactionType type;
  final Money amount;
  final DateTime occurredAt;
  final String accountId;
  final String? counterAccountId;
  final String categoryId;
  final String merchant;
  final String note;
  final EntrySource source;
  final String fingerprint;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? importBatchId;

  LedgerTransaction copyWith({
    TransactionType? type,
    Money? amount,
    DateTime? occurredAt,
    String? accountId,
    Object? counterAccountId = _unset,
    String? categoryId,
    String? merchant,
    String? note,
    DateTime? updatedAt,
  }) {
    return LedgerTransaction(
      id: id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      occurredAt: occurredAt ?? this.occurredAt,
      accountId: accountId ?? this.accountId,
      counterAccountId: identical(counterAccountId, _unset) ? this.counterAccountId : counterAccountId as String?,
      categoryId: categoryId ?? this.categoryId,
      merchant: merchant ?? this.merchant,
      note: note ?? this.note,
      source: source,
      fingerprint: fingerprint,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      importBatchId: importBatchId,
    );
  }
}

const Object _unset = Object();
