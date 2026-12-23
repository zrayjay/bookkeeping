import '../../../core/money/money.dart';
import '../../ledger/entities/ledger_enums.dart';

class ParsedBill {
  const ParsedBill({
    required this.type,
    required this.amount,
    required this.merchant,
    required this.occurredAt,
    required this.channel,
    required this.confidence,
    required this.rawText,
    this.needsReview = false,
    this.reviewReason,
    this.categoryHint = '',
  });

  final TransactionType type;
  final Money amount;
  final String merchant;
  final DateTime occurredAt;
  final String channel;
  final double confidence;
  final String rawText;
  final bool needsReview;
  final String? reviewReason;
  final String categoryHint;
}
