import '../../ledger/entities/ledger_enums.dart';

enum ChatIntent { query, record, chat }

enum ChatQueryPeriod { today, month, year }

class ChatQuerySpec {
  const ChatQuerySpec({
    this.period = ChatQueryPeriod.month,
    this.month,
    this.type,
    this.category = '',
    this.merchant = '',
    this.account = '',
    this.amountYuan = '',
    this.minYuan = '',
    this.maxYuan = '',
    this.overYuan = '',
    this.underYuan = '',
  });

  final ChatQueryPeriod period;
  final DateTime? month;
  final TransactionType? type;
  final String category;
  final String merchant;
  final String account;
  final String amountYuan;
  final String minYuan;
  final String maxYuan;
  final String overYuan;
  final String underYuan;
}

class ChatRecordSpec {
  const ChatRecordSpec({
    required this.type,
    required this.amountYuan,
    this.merchant = '',
    this.category = '',
    this.account = '',
    this.counterAccount = '',
    this.occurredAt,
    this.note = '',
  });

  final TransactionType type;
  final String amountYuan;
  final String merchant;
  final String category;
  final String account;
  final String counterAccount;
  final DateTime? occurredAt;
  final String note;
}

class ChatAction {
  const ChatAction({
    required this.intent,
    required this.reply,
    this.query,
    this.record,
  });

  final ChatIntent intent;
  final String reply;
  final ChatQuerySpec? query;
  final ChatRecordSpec? record;
}
