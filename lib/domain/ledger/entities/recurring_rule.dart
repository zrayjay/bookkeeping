import 'ledger_enums.dart';

enum RecurringFrequency { daily, weekly, monthly, yearly }

extension RecurringFrequencyLabel on RecurringFrequency {
  String get label {
    switch (this) {
      case RecurringFrequency.daily:
        return '每天';
      case RecurringFrequency.weekly:
        return '每周';
      case RecurringFrequency.monthly:
        return '每月';
      case RecurringFrequency.yearly:
        return '每年';
    }
  }
}

class RecurringRule {
  const RecurringRule({
    required this.id,
    required this.type,
    required this.amountFen,
    required this.accountId,
    required this.categoryId,
    required this.merchant,
    required this.note,
    required this.frequency,
    required this.interval,
    required this.anchorDay,
    required this.nextDueAt,
    required this.enabled,
    required this.autoPost,
    required this.createdAt,
    required this.updatedAt,
    this.counterAccountId,
    this.anchorMonth,
    this.weekday,
    this.endAt,
    this.lastPostedAt,
  });

  final String id;
  final TransactionType type;
  final int amountFen;
  final String accountId;
  final String? counterAccountId;
  final String categoryId;
  final String merchant;
  final String note;
  final RecurringFrequency frequency;
  final int interval;
  final int anchorDay;
  final int? anchorMonth;
  final int? weekday;
  final DateTime nextDueAt;
  final DateTime? endAt;
  final bool enabled;
  final bool autoPost;
  final DateTime? lastPostedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  RecurringRule copyWith({
    TransactionType? type,
    int? amountFen,
    String? accountId,
    Object? counterAccountId = _unset,
    String? categoryId,
    String? merchant,
    String? note,
    RecurringFrequency? frequency,
    int? interval,
    int? anchorDay,
    Object? anchorMonth = _unset,
    Object? weekday = _unset,
    DateTime? nextDueAt,
    Object? endAt = _unset,
    bool? enabled,
    bool? autoPost,
    Object? lastPostedAt = _unset,
    DateTime? updatedAt,
  }) {
    return RecurringRule(
      id: id,
      type: type ?? this.type,
      amountFen: amountFen ?? this.amountFen,
      accountId: accountId ?? this.accountId,
      counterAccountId: identical(counterAccountId, _unset)
          ? this.counterAccountId
          : counterAccountId as String?,
      categoryId: categoryId ?? this.categoryId,
      merchant: merchant ?? this.merchant,
      note: note ?? this.note,
      frequency: frequency ?? this.frequency,
      interval: interval ?? this.interval,
      anchorDay: anchorDay ?? this.anchorDay,
      anchorMonth: identical(anchorMonth, _unset) ? this.anchorMonth : anchorMonth as int?,
      weekday: identical(weekday, _unset) ? this.weekday : weekday as int?,
      nextDueAt: nextDueAt ?? this.nextDueAt,
      endAt: identical(endAt, _unset) ? this.endAt : endAt as DateTime?,
      enabled: enabled ?? this.enabled,
      autoPost: autoPost ?? this.autoPost,
      lastPostedAt: identical(lastPostedAt, _unset) ? this.lastPostedAt : lastPostedAt as DateTime?,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class RecurringDueItem {
  const RecurringDueItem({
    required this.rule,
    required this.dueAt,
  });

  final RecurringRule rule;
  final DateTime dueAt;

  String get fingerprint => recurringFingerprint(rule.id, dueAt);
}

String recurringFingerprint(String ruleId, DateTime dueAt) {
  final local = DateTime(dueAt.year, dueAt.month, dueAt.day);
  final stamp =
      '${local.year}${local.month.toString().padLeft(2, '0')}${local.day.toString().padLeft(2, '0')}';
  return 'recurring-$ruleId-$stamp';
}

const Object _unset = Object();
