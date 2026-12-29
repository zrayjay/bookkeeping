import 'package:bookkeeping/application/ledger/recurring_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/recurring_rule.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository ledger;
  late InMemoryRecurringRuleRepository rules;
  final clock = FixedClock(DateTime(2026, 12, 28, 10));

  setUp(() async {
    ledger = InMemoryLedgerRepository();
    rules = InMemoryRecurringRuleRepository();
    await ledger.ensureSeeded();
  });

  test('saves a monthly rule and posts due bills once', () async {
    final saved = await SaveRecurringRule(rules, ledger, clock).call(
      SaveRecurringRuleCommand(
        type: TransactionType.expense,
        amountYuan: '2500',
        accountId: 'cash',
        categoryId: 'housing',
        merchant: '房租',
        note: '',
        frequency: RecurringFrequency.monthly,
        startAt: DateTime(2026, 11, 28),
      ),
    );
    expect(saved.isSuccess, isTrue);

    final due = await ListDueRecurringBills(rules, clock).call();
    expect(due, hasLength(2));

    final posted = await PostDueRecurringBills(rules, ledger, clock).call();
    expect(posted.requireValue, 2);
    expect(await ledger.listTransactions(), hasLength(2));
    expect((await ledger.listTransactions()).every((tx) => tx.source.name == 'recurring'), isTrue);

    final again = await PostDueRecurringBills(rules, ledger, clock).call();
    expect(again.requireValue, 0);
    expect(await ListDueRecurringBills(rules, clock).call(), isEmpty);
  });

  test('skip advances the next due date without posting', () async {
    final saved = await SaveRecurringRule(rules, ledger, clock).call(
      SaveRecurringRuleCommand(
        type: TransactionType.expense,
        amountYuan: '18',
        accountId: 'alipay',
        categoryId: 'fun',
        merchant: '会员',
        note: '',
        frequency: RecurringFrequency.monthly,
        startAt: DateTime(2026, 12, 28),
      ),
    );
    final skipped = await SkipDueRecurringBill(rules, clock).call(
      ruleId: saved.requireValue.id,
      dueAt: DateTime(2026, 12, 28),
    );
    expect(skipped.isSuccess, isTrue);
    expect(await ledger.listTransactions(), isEmpty);
    expect((await rules.find(saved.requireValue.id))!.nextDueAt, DateTime(2027, 1, 28));
  });

  test('auto post only handles rules marked automatic', () async {
    await SaveRecurringRule(rules, ledger, clock).call(
      SaveRecurringRuleCommand(
        type: TransactionType.income,
        amountYuan: '8000',
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        frequency: RecurringFrequency.monthly,
        startAt: DateTime(2026, 12, 28),
        autoPost: true,
      ),
    );
    await SaveRecurringRule(rules, ledger, clock).call(
      SaveRecurringRuleCommand(
        type: TransactionType.expense,
        amountYuan: '30',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '早餐',
        note: '',
        frequency: RecurringFrequency.monthly,
        startAt: DateTime(2026, 12, 28),
      ),
    );

    final posted = await PostDueRecurringBills(rules, ledger, clock).call(autoOnly: true);
    expect(posted.requireValue, 1);
    expect((await ledger.listTransactions()).single.merchant, '工资');
    expect(await ListDueRecurringBills(rules, clock).call(), hasLength(1));
  });
}
