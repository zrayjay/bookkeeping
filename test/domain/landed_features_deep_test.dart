import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/entities/recurring_rule.dart';
import 'package:bookkeeping/domain/ledger/services/category_budget_calculator.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_csv_exporter.dart';
import 'package:bookkeeping/domain/ledger/services/recurring_schedule_policy.dart';
import 'package:bookkeeping/domain/migration/auto_backup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const schedule = RecurringSchedulePolicy();

  RecurringRule rule({
    RecurringFrequency frequency = RecurringFrequency.monthly,
    int interval = 1,
    int anchorDay = 31,
    int? anchorMonth,
    int? weekday,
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
      weekday: weekday,
      nextDueAt: nextDueAt ?? DateTime(2026, 1, 31),
      endAt: endAt,
      enabled: enabled,
      autoPost: false,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
  }

  LedgerTransaction tx({
    required String id,
    required TransactionType type,
    required int fen,
    required DateTime occurredAt,
    String categoryId = 'food',
    String merchant = '面馆',
    String? counterAccountId,
  }) {
    return LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: occurredAt,
      accountId: 'cash',
      counterAccountId: counterAccountId,
      categoryId: categoryId,
      merchant: merchant,
      note: '',
      source: EntrySource.manual,
      fingerprint: id,
      createdAt: occurredAt,
      updatedAt: occurredAt,
    );
  }

  test('daily weekly and yearly schedules advance by interval', () {
    expect(
      schedule.advance(rule(frequency: RecurringFrequency.daily, interval: 3), DateTime(2026, 12, 28)),
      DateTime(2026, 12, 31),
    );
    expect(
      schedule.advance(rule(frequency: RecurringFrequency.weekly, interval: 2), DateTime(2026, 12, 28)),
      DateTime(2027, 1, 11),
    );
    expect(
      schedule.advance(
        rule(
          frequency: RecurringFrequency.yearly,
          interval: 1,
          anchorDay: 29,
          anchorMonth: 2,
          nextDueAt: DateTime(2024, 2, 29),
        ),
        DateTime(2024, 2, 29),
      ),
      DateTime(2025, 2, 28),
    );
    expect(
      schedule.advance(
        rule(
          frequency: RecurringFrequency.yearly,
          interval: 1,
          anchorDay: 29,
          anchorMonth: 2,
        ),
        DateTime(2027, 2, 28),
      ),
      DateTime(2028, 2, 29),
    );
  });

  test('due occurrences include today, skip future starts, and cap catch-up', () {
    expect(
      schedule.dueOccurrences(rule(nextDueAt: DateTime(2026, 12, 28)), DateTime(2026, 12, 28, 8)),
      [DateTime(2026, 12, 28)],
    );
    expect(
      schedule.dueOccurrences(rule(nextDueAt: DateTime(2026, 12, 29)), DateTime(2026, 12, 28, 23)),
      isEmpty,
    );
    expect(
      schedule.dueOccurrences(
        rule(frequency: RecurringFrequency.daily, nextDueAt: DateTime(2026, 11, 1), anchorDay: 1),
        DateTime(2026, 12, 28),
      ),
      hasLength(RecurringSchedulePolicy.maxCatchUp),
    );
    expect(
      schedule.dueOccurrences(
        rule(nextDueAt: DateTime(2026, 12, 15), endAt: DateTime(2026, 12, 15)),
        DateTime(2026, 12, 28),
      ),
      [DateTime(2026, 12, 15)],
    );
  });

  test('category budget ignores income and transfer, and never reports negative spend', () {
    const categories = [
      Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
      Category(id: 'salary', name: '工资', type: TransactionType.income, sortOrder: 2),
    ];
    final items = const CategoryBudgetCalculator().summarize(
      categories: categories,
      budgets: const {'food': 10000, 'salary': 80000},
      month: DateTime(2026, 12, 18),
      transactions: [
        tx(id: '1', type: TransactionType.expense, fen: 3000, occurredAt: DateTime(2026, 12, 2, 12)),
        tx(id: '2', type: TransactionType.refund, fen: 5000, occurredAt: DateTime(2026, 12, 3, 9)),
        tx(id: '3', type: TransactionType.income, fen: 9000, occurredAt: DateTime(2026, 12, 4), categoryId: 'salary'),
        tx(
          id: '4',
          type: TransactionType.transfer,
          fen: 2000,
          occurredAt: DateTime(2026, 12, 5),
          counterAccountId: 'alipay',
        ),
        tx(id: '5', type: TransactionType.expense, fen: 1200, occurredAt: DateTime(2026, 11, 30, 23)),
      ],
    );

    expect(items, hasLength(1));
    expect(items.single.spentFen, 0);
    expect(items.single.remainingFen, 10000);
    expect(items.single.overspent, isFalse);
  });

  test('auto backup overdue uses calendar days and ignores disabled settings', () {
    const disabled = AutoBackupSettings(enabled: false, intervalDays: 7);
    expect(disabled.overdue(DateTime(2026, 12, 28, 9)), isFalse);

    const never = AutoBackupSettings(enabled: true, intervalDays: 7);
    expect(never.overdue(DateTime(2026, 12, 28, 9)), isTrue);

    final recent = AutoBackupSettings(
      enabled: true,
      intervalDays: 7,
      lastBackupAt: DateTime(2026, 12, 21, 23),
    );
    expect(recent.overdue(DateTime(2026, 12, 27, 1)), isFalse);
    expect(recent.overdue(DateTime(2026, 12, 28, 1)), isTrue);
  });

  test('csv export covers transfers, quotes, newlines and missing names', () {
    final csv = const LedgerCsvExporter().export(
      accounts: const [],
      categories: const [],
      transactions: [
        tx(
          id: '2',
          type: TransactionType.transfer,
          fen: 5000,
          occurredAt: DateTime(2026, 12, 9, 8),
          merchant: '互转',
          counterAccountId: 'alipay',
        ),
        tx(
          id: '1',
          type: TransactionType.expense,
          fen: 1250,
          occurredAt: DateTime(2026, 12, 8, 12),
          merchant: '面馆"分店',
        ).copyWith(note: '午餐\n加面'),
      ],
    );

    final lines = csv.split('\n');
    expect(lines.first, '日期,类型,金额,分类,支付方式,转入方式,商户,备注,来源');
    expect(csv, contains('2026-12-08,支出,12.50,food,cash,,"面馆""分店","午餐'));
    expect(csv, contains('2026-12-09,转账,50.00,food,cash,alipay,互转,,手动'));
  });
}
