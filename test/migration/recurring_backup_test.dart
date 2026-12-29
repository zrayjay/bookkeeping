import 'dart:convert';

import 'package:bookkeeping/application/ledger/recurring_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/recurring_rule.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup roundtrip keeps recurring rules and category budgets', () async {
    final source = InMemoryLedgerRepository();
    final rules = InMemoryRecurringRuleRepository();
    final budgets = InMemoryCategoryBudgetStore();
    await source.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 28, 11));
    await SaveRecurringRule(rules, source, clock).call(
      SaveRecurringRuleCommand(
        type: TransactionType.expense,
        amountYuan: '99',
        accountId: 'cash',
        categoryId: 'housing',
        merchant: '房租',
        note: '',
        frequency: RecurringFrequency.monthly,
        startAt: DateTime(2026, 12, 28),
      ),
    );
    await budgets.save({'food': 80000});

    final exported = await ExportLedgerBackup(
      repository: source,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
      recurringRules: rules,
      categoryBudgets: budgets,
    ).call();
    final decoded = const LedgerBackupCodec().decode(exported.requireValue);
    expect(decoded.requireValue.recurringRules, hasLength(1));
    expect(decoded.requireValue.categoryBudgets['food'], 80000);

    final target = InMemoryLedgerRepository();
    final targetRules = InMemoryRecurringRuleRepository();
    final targetBudgets = InMemoryCategoryBudgetStore();
    await target.ensureSeeded();
    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      recurringRules: targetRules,
      categoryBudgets: targetBudgets,
    ).call(decoded.requireValue);
    expect(restored.isSuccess, isTrue);
    expect(await targetRules.list(), hasLength(1));
    expect(await targetBudgets.load(), {'food': 80000});
  });

  test('old backup without recurring fields still restores', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 28, 11));
    final exported = await ExportLedgerBackup(
      repository: source,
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
    final bytes = utf8.encode(jsonEncode({...json, 'checksum': checksum}));

    final decoded = const LedgerBackupCodec().decode(bytes);
    expect(decoded.isSuccess, isTrue);
    expect(decoded.requireValue.recurringRules, isEmpty);
    expect(decoded.requireValue.categoryBudgets, isEmpty);
  });
}
