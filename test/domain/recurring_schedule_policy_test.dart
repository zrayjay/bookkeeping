import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/recurring_rule.dart';
import 'package:bookkeeping/domain/ledger/services/recurring_schedule_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const policy = RecurringSchedulePolicy();

  RecurringRule rule({
    RecurringFrequency frequency = RecurringFrequency.monthly,
    int interval = 1,
    int anchorDay = 31,
    int? anchorMonth,
    DateTime? nextDueAt,
    DateTime? endAt,
    bool enabled = true,
  }) {
    return RecurringRule(
      id: 'r1',
      type: TransactionType.expense,
      amountFen: 1000,
      accountId: 'cash',
      categoryId: 'housing',
      merchant: '房租',
      note: '',
      frequency: frequency,
      interval: interval,
      anchorDay: anchorDay,
      anchorMonth: anchorMonth,
      nextDueAt: nextDueAt ?? DateTime(2026, 1, 31),
      endAt: endAt,
      enabled: enabled,
      autoPost: false,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
  }

  test('monthly schedule keeps the anchor day and clamps short months', () {
    final january = rule();
    final february = policy.advance(january, DateTime(2026, 1, 31));
    expect(february, DateTime(2026, 2, 28));
    final march = policy.advance(january, february);
    expect(march, DateTime(2026, 3, 31));
  });

  test('due occurrences catch up until today and stop at the end date', () {
    final items = policy.dueOccurrences(
      rule(nextDueAt: DateTime(2026, 10, 31), endAt: DateTime(2026, 12, 15)),
      DateTime(2026, 12, 28),
    );
    expect(items, [DateTime(2026, 10, 31), DateTime(2026, 11, 30)]);
  });

  test('disabled rules produce no due dates', () {
    expect(
      policy.dueOccurrences(rule(enabled: false), DateTime(2026, 12, 28)),
      isEmpty,
    );
  });
}
