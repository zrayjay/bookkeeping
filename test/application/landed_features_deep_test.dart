import 'dart:convert';

import 'package:bookkeeping/application/ledger/account_commands.dart';
import 'package:bookkeeping/application/ledger/category_budget_commands.dart';
import 'package:bookkeeping/application/ledger/category_commands.dart';
import 'package:bookkeeping/application/ledger/export_ledger_csv.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/ledger/recurring_commands.dart';
import 'package:bookkeeping/application/migration/auto_backup_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/recurring_rule.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_auto_backup_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_local_backup_archive.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository ledger;
  late InMemoryRecurringRuleRepository rules;
  late InMemoryCategoryBudgetStore budgets;
  final clock = FixedClock(DateTime(2026, 12, 28, 10));

  setUp(() async {
    ledger = InMemoryLedgerRepository();
    rules = InMemoryRecurringRuleRepository();
    budgets = InMemoryCategoryBudgetStore();
    await ledger.ensureSeeded();
  });

  Future<RecurringRule> saveRule({
    String? id,
    TransactionType type = TransactionType.expense,
    String amountYuan = '25',
    String accountId = 'cash',
    String? counterAccountId,
    String categoryId = 'housing',
    String merchant = '房租',
    RecurringFrequency frequency = RecurringFrequency.monthly,
    DateTime? startAt,
    DateTime? endAt,
    bool enabled = true,
    bool autoPost = false,
    int interval = 1,
  }) async {
    final saved = await SaveRecurringRule(rules, ledger, clock).call(
      SaveRecurringRuleCommand(
        id: id,
        type: type,
        amountYuan: amountYuan,
        accountId: accountId,
        counterAccountId: counterAccountId,
        categoryId: categoryId,
        merchant: merchant,
        note: '',
        frequency: frequency,
        interval: interval,
        startAt: startAt ?? DateTime(2026, 12, 28),
        endAt: endAt,
        enabled: enabled,
        autoPost: autoPost,
      ),
    );
    expect(saved.isSuccess, isTrue, reason: saved.isFailure ? saved.failure.message : null);
    return saved.requireValue;
  }

  test('rejects refund, dates before 2020, bad interval and mismatched category', () async {
    final save = SaveRecurringRule(rules, ledger, clock);
    expect(
      (await save.call(
        SaveRecurringRuleCommand(
          type: TransactionType.refund,
          amountYuan: '10',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '退款',
          note: '',
          frequency: RecurringFrequency.monthly,
          startAt: DateTime(2026, 12, 28),
        ),
      )).isFailure,
      isTrue,
    );
    // 开始日期没有下限，早于 2020 年的周期账也能保存。
    expect(
      (await save.call(
        SaveRecurringRuleCommand(
          type: TransactionType.expense,
          amountYuan: '10',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '旧账',
          note: '',
          frequency: RecurringFrequency.monthly,
          startAt: DateTime(2019, 12, 31),
        ),
      )).isSuccess,
      isTrue,
    );
    expect(
      (await save.call(
        SaveRecurringRuleCommand(
          type: TransactionType.expense,
          amountYuan: '10',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '间隔',
          note: '',
          frequency: RecurringFrequency.daily,
          interval: 31,
          startAt: DateTime(2026, 12, 28),
        ),
      )).isFailure,
      isTrue,
    );
    expect(
      (await save.call(
        SaveRecurringRuleCommand(
          type: TransactionType.income,
          amountYuan: '10',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '工资',
          note: '',
          frequency: RecurringFrequency.monthly,
          startAt: DateTime(2026, 12, 28),
        ),
      )).isFailure,
      isTrue,
    );
    expect(
      (await save.call(
        SaveRecurringRuleCommand(
          type: TransactionType.transfer,
          amountYuan: '10',
          accountId: 'cash',
          counterAccountId: 'cash',
          categoryId: 'food',
          merchant: '互转',
          note: '',
          frequency: RecurringFrequency.monthly,
          startAt: DateTime(2026, 12, 28),
        ),
      )).isFailure,
      isTrue,
    );
  });

  test('editing amount keeps the next due date after earlier posts', () async {
    final created = await saveRule(startAt: DateTime(2026, 11, 28));
    await PostDueRecurringBills(rules, ledger, clock).call();
    final posted = await rules.find(created.id);
    expect(posted!.nextDueAt, DateTime(2027, 1, 28));

    final edited = await SaveRecurringRule(rules, ledger, clock).call(
      SaveRecurringRuleCommand(
        id: created.id,
        type: TransactionType.expense,
        amountYuan: '30',
        accountId: 'cash',
        categoryId: 'housing',
        merchant: '房租',
        note: '调价',
        frequency: RecurringFrequency.monthly,
        startAt: posted.nextDueAt,
      ),
    );
    expect(edited.requireValue.nextDueAt, DateTime(2027, 1, 28));
    expect(edited.requireValue.lastPostedAt, isNotNull);
    expect(edited.requireValue.amountFen, 3000);
  });

  test('disabled rules cannot be posted or skipped through a due date', () async {
    final created = await saveRule(enabled: false);
    final posted = await PostDueRecurringBills(rules, ledger, clock).call(
      ruleId: created.id,
      dueAt: DateTime(2026, 12, 28),
    );
    expect(posted.isFailure, isTrue);
    expect(await ledger.listTransactions(), isEmpty);

    final skipped = await SkipDueRecurringBill(rules, clock).call(
      ruleId: created.id,
      dueAt: DateTime(2026, 12, 28),
    );
    expect(skipped.isFailure, isTrue);
    expect((await rules.find(created.id))!.nextDueAt, DateTime(2026, 12, 28));
  });

  test('posting one catch-up bill leaves later dues, and fingerprints stay unique', () async {
    final created = await saveRule(startAt: DateTime(2026, 10, 28));
    expect(await ListDueRecurringBills(rules, clock).call(), hasLength(3));

    final first = await PostDueRecurringBills(rules, ledger, clock).call(
      ruleId: created.id,
      dueAt: DateTime(2026, 10, 28),
    );
    expect(first.requireValue, 1);
    expect(await ListDueRecurringBills(rules, clock).call(), hasLength(2));

    final rest = await PostDueRecurringBills(rules, ledger, clock).call();
    expect(rest.requireValue, 2);
    final txs = await ledger.listTransactions();
    expect(txs.map((item) => item.fingerprint).toSet(), hasLength(3));
    expect(txs.every((item) => item.source == EntrySource.recurring), isTrue);
    expect(txs.every((item) => item.occurredAt.hour == 9), isTrue);
  });

  test('catch-up posts at most 36 bills and continues next time', () async {
    await saveRule(
      frequency: RecurringFrequency.daily,
      startAt: DateTime(2026, 11, 1),
      merchant: '地铁',
      categoryId: 'food',
    );
    final first = await PostDueRecurringBills(rules, ledger, clock).call();
    expect(first.requireValue, 36);
    expect(await ListDueRecurringBills(rules, clock).call(), isNotEmpty);

    final second = await PostDueRecurringBills(rules, ledger, clock).call();
    expect(second.requireValue, greaterThan(0));
    expect(await ListDueRecurringBills(rules, clock).call(), isEmpty);
  });

  test('future start is saved but not due, and ending a rule disables it after the last post', () async {
    final future = await saveRule(startAt: DateTime(2027, 1, 5), merchant: '明年');
    expect(await ListDueRecurringBills(rules, clock).call(), isEmpty);
    expect((await rules.find(future.id))!.nextDueAt, DateTime(2027, 1, 5));

    final ending = await saveRule(
      startAt: DateTime(2026, 12, 28),
      endAt: DateTime(2026, 12, 28),
      merchant: '末期',
    );
    await PostDueRecurringBills(rules, ledger, clock).call(ruleId: ending.id, dueAt: DateTime(2026, 12, 28));
    final ended = await rules.find(ending.id);
    expect(ended!.enabled, isFalse);
    expect(await ListDueRecurringBills(rules, clock).call(), isEmpty);
  });

  test('transfer rules post both sides and skip only the current due', () async {
    final created = await saveRule(
      type: TransactionType.transfer,
      accountId: 'cash',
      counterAccountId: 'alipay',
      categoryId: 'food',
      merchant: '还信用卡',
      startAt: DateTime(2026, 11, 28),
    );
    final skipped = await SkipDueRecurringBill(rules, clock).call(
      ruleId: created.id,
      dueAt: DateTime(2026, 12, 28),
    );
    expect(skipped.isFailure, isTrue);

    await SkipDueRecurringBill(rules, clock).call(
      ruleId: created.id,
      dueAt: DateTime(2026, 11, 28),
    );
    await PostDueRecurringBills(rules, ledger, clock).call();
    final tx = (await ledger.listTransactions()).single;
    expect(tx.type, TransactionType.transfer);
    expect(tx.accountId, 'cash');
    expect(tx.counterAccountId, 'alipay');
  });

  test('deleting an account keeps transfer recurring accounts distinct', () async {
    await saveRule(
      type: TransactionType.transfer,
      accountId: 'cash',
      counterAccountId: 'alipay',
      categoryId: 'food',
      merchant: '互转',
    );
    final deleted = await DeleteAccount(ledger, recurringRules: rules).call('alipay');
    expect(deleted.isSuccess, isTrue);
    final rule = (await rules.list()).single;
    expect(rule.accountId, isNot(rule.counterAccountId));
    expect(rule.counterAccountId, isNotNull);
  });

  test('deleting a category reassigns recurring rules and drops its budget', () async {
    await saveRule(categoryId: 'food', merchant: '早餐');
    await budgets.save({'food': 20000, 'housing': 30000});
    final deleted = await DeleteCategory(
      ledger,
      recurringRules: rules,
      categoryBudgets: budgets,
    ).call('food');
    expect(deleted.isSuccess, isTrue);
    expect((await rules.list()).single.categoryId, isNot('food'));
    expect(await budgets.load(), {'housing': 30000});
  });

  test('category budgets reject income categories and treat zero as unlimited', () async {
    final save = SaveCategoryBudget(budgets, ledger);
    expect((await save.call(categoryId: 'salary', amountYuan: '100')).isFailure, isTrue);
    expect((await save.call(categoryId: 'food', amountYuan: '80')).isSuccess, isTrue);
    expect(await budgets.load(), {'food': 8000});
    expect((await save.call(categoryId: 'food', amountYuan: '0.00')).isSuccess, isTrue);
    expect(await budgets.load(), isEmpty);
    expect((await save.call(categoryId: 'missing', amountYuan: '10')).isFailure, isTrue);
    expect((await save.call(categoryId: 'food', amountYuan: '-1')).isFailure, isTrue);
  });

  test('auto backup rejects bad intervals, force works, and manual backup resets overdue', () async {
    final store = InMemoryAutoBackupStore();
    expect(
      (await SaveAutoBackupSettings(store).call(enabled: true, intervalDays: 0)).isFailure,
      isTrue,
    );
    await SaveAutoBackupSettings(store).call(enabled: true, intervalDays: 7);
    final archive = InMemoryLocalBackupArchive();
    final exporter = ExportLedgerBackup(
      repository: ledger,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
      recurringRules: rules,
      categoryBudgets: budgets,
    );
    final runner = RunAutoBackup(exporter: exporter, store: store, archive: archive, clock: clock);
    expect((await runner.call()).isSuccess, isTrue);
    expect((await runner.call()).isFailure, isTrue);
    expect((await runner.call(force: true)).isSuccess, isTrue);

    await store.save(
      (await store.load()).copyWith(lastBackupAt: DateTime(2026, 12, 1, 9)),
    );
    expect((await store.load()).overdue(clock.now()), isTrue);
    await MarkManualBackup(store, clock).call();
    expect((await store.load()).overdue(clock.now()), isFalse);
  });

  test('csv export writes a BOM and header even when the ledger is empty', () async {
    final exported = await ExportLedgerCsv(ledger).call();
    expect(exported.isSuccess, isTrue);
    expect(exported.requireValue.take(3).toList(), [0xEF, 0xBB, 0xBF]);
    final text = utf8.decode(exported.requireValue.skip(3).toList());
    expect(text, contains('日期,类型,金额,分类,支付方式,转入方式,商户,备注,来源'));
    expect(ExportLedgerCsv(ledger).fileName(DateTime(2026, 12, 8)), '记账流水-20261208.csv');
  });

  test('backup rejects refund recurring rules and income category budgets', () async {
    await saveRule();
    await budgets.save({'food': 5000});
    final exported = await ExportLedgerBackup(
      repository: ledger,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
      recurringRules: rules,
      categoryBudgets: budgets,
    ).call();
    final json = Map<String, Object?>.from(jsonDecode(utf8.decode(exported.requireValue)) as Map);
    json.remove('checksum');
    final rulesJson = [
      for (final item in json['recurringRules'] as List) Map<String, Object?>.from(item as Map),
    ];
    rulesJson.first['type'] = 'refund';
    json['recurringRules'] = rulesJson;
    json['categoryBudgets'] = {'salary': 1000};
    final checksum = sha256.convert(utf8.encode(jsonEncode(json))).toString();
    final decoded = const LedgerBackupCodec().decode(utf8.encode(jsonEncode({...json, 'checksum': checksum})));
    expect(decoded.isFailure, isTrue);
  });

  test('restoring an old backup replaces current recurring rules with an empty list', () async {
    await saveRule();
    await budgets.save({'food': 5000});
    final exported = await ExportLedgerBackup(
      repository: ledger,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
    ).call();
    final json = Map<String, Object?>.from(jsonDecode(utf8.decode(exported.requireValue)) as Map);
    json.remove('checksum');
    json['version'] = 1;
    json.remove('recurringRules');
    json.remove('categoryBudgets');
    final checksum = sha256.convert(utf8.encode(jsonEncode(json))).toString();
    final decoded = const LedgerBackupCodec().decode(utf8.encode(jsonEncode({...json, 'checksum': checksum})));
    expect(decoded.isSuccess, isTrue);

    final restored = await RestoreLedgerBackup(
      repository: ledger,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      recurringRules: rules,
      categoryBudgets: budgets,
    ).call(decoded.requireValue);
    expect(restored.isSuccess, isTrue);
    expect(await rules.list(), isEmpty);
    expect(await budgets.load(), isEmpty);
  });

  test('manual entries still post independently of recurring fingerprints', () async {
    await AddManualEntry(ledger, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        occurredAt: DateTime(2026, 12, 28, 12),
      ),
    );
    await saveRule(categoryId: 'food', merchant: '早餐', amountYuan: '8');
    await PostDueRecurringBills(rules, ledger, clock).call();
    expect(await ledger.listTransactions(), hasLength(2));
  });
}
