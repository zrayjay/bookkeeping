import '../../../core/money/money.dart';
import '../../ledger/entities/ledger_enums.dart';

class CaptureDraft {
  const CaptureDraft({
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
    required this.rawText,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.counterAccountId,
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
  final String rawText;
  final String reason;
  final DraftStatus status;
  final DateTime createdAt;

  CaptureDraft copyWith({
    TransactionType? type,
    Money? amount,
    DateTime? occurredAt,
    String? accountId,
    Object? counterAccountId = _unset,
    String? categoryId,
    String? merchant,
    String? note,
    DraftStatus? status,
  }) {
    return CaptureDraft(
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
      rawText: rawText,
      reason: reason,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }
}

const Object _unset = Object();
