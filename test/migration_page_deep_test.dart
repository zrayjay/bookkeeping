import 'dart:convert';

import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/migration/ledger_backup.dart';
import 'package:bookkeeping/features/settings/migration_page.dart';
import 'package:bookkeeping/features/settings/migration_receive_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBackupPicker implements BackupFilePicker {
  _FakeBackupPicker(this.result);

  PickedBackupFile? result;

  @override
  Future<PickedBackupFile?> pick() async => result;
}

void main() {
  Future<List<int>> exportSeeded(InMemoryLedgerRepository repo) async {
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: FixedClock(DateTime(2026, 12, 23, 11)),
    ).call();
    return exported.requireValue;
  }

  Future<void> useTallSurface(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    required InMemoryLedgerRepository repo,
    required BackupFilePicker picker,
  }) async {
    await useTallSurface(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          backupFilePickerProvider.overrideWithValue(picker),
          recurringRuleRepositoryProvider.overrideWithValue(InMemoryRecurringRuleRepository()),
          categoryBudgetStoreProvider.overrideWithValue(InMemoryCategoryBudgetStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const MigrationPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('invalid backup shows error and hides restore', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpPage(
      tester,
      repo: repo,
      picker: _FakeBackupPicker(
        PickedBackupFile(name: 'bad.json', bytes: utf8.encode('{"format":"other"}')),
      ),
    );

    await tester.tap(find.text('选择备份文件'));
    await tester.pumpAndSettle();
    expect(find.text('这不是记账 App 的备份文件'), findsOneWidget);
    expect(find.text('恢复这份备份'), findsNothing);
  });

  testWidgets('cancel restore keeps current ledger', (tester) async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    await AddManualEntry(source, FixedClock(DateTime(2026, 12, 23, 11))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18.50',
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    await AddManualEntry(target, FixedClock(DateTime(2026, 12, 23, 11))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '9.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '旧账',
        note: '',
        occurredAt: DateTime(2026, 12, 19, 10),
      ),
    );

    await pumpPage(
      tester,
      repo: target,
      picker: _FakeBackupPicker(
        PickedBackupFile(name: 'from-ios.json', bytes: await exportSeeded(source)),
      ),
    );
    await tester.tap(find.text('选择备份文件'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('恢复这份备份'), 200);
    await tester.tap(find.text('恢复这份备份'));
    await tester.pumpAndSettle();
    expect(find.text('恢复备份'), findsOneWidget);
    expect(find.textContaining('支付方式'), findsWidgets);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect((await target.listTransactions()).single.merchant, '旧账');
    expect(find.text('恢复这份备份'), findsOneWidget);
  });

  testWidgets('confirm restore replaces ledger and pops page', (tester) async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    await AddManualEntry(source, FixedClock(DateTime(2026, 12, 23, 11))).call(
      AddManualEntryCommand(
        type: TransactionType.income,
        amountYuan: '100.00',
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '公司',
        note: '',
        occurredAt: DateTime(2026, 12, 20, 10),
      ),
    );
    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    await AddManualEntry(target, FixedClock(DateTime(2026, 12, 23, 11))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '9.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '旧账',
        note: '',
        occurredAt: DateTime(2026, 12, 19, 10),
      ),
    );

    await useTallSurface(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(target),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          backupFilePickerProvider.overrideWithValue(
            _FakeBackupPicker(
              PickedBackupFile(name: 'from-ios.json', bytes: await exportSeeded(source)),
            ),
          ),
          recurringRuleRepositoryProvider.overrideWithValue(InMemoryRecurringRuleRepository()),
          categoryBudgetStoreProvider.overrideWithValue(InMemoryCategoryBudgetStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const MigrationPage()),
                  );
                },
                child: const Text('打开迁移'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开迁移'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择备份文件'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('恢复这份备份'), 200);
    await tester.tap(find.text('恢复这份备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();
    expect(find.text('备份已恢复'), findsOneWidget);
    expect((await target.listTransactions()).single.merchant, '公司');
    expect(find.text('打开迁移'), findsOneWidget);
  });

  testWidgets('picker cancel keeps previous preview', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final picker = _FakeBackupPicker(
      PickedBackupFile(name: 'from-ios.json', bytes: await exportSeeded(repo)),
    );
    await pumpPage(tester, repo: repo, picker: picker);
    await tester.tap(find.text('选择备份文件'));
    await tester.pumpAndSettle();
    expect(find.text('from-ios.json'), findsOneWidget);

    picker.result = null;
    await tester.tap(find.text('选择备份文件'));
    await tester.pumpAndSettle();
    expect(find.text('from-ios.json'), findsOneWidget);
    expect(find.text('恢复这份备份'), findsOneWidget);
  });

  testWidgets('receive page manual form rejects empty fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const MigrationReceivePage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('手动输入'));
    await tester.pumpAndSettle();
    expect(find.text('开始接收'), findsOneWidget);
    await tester.tap(find.text('开始接收'));
    await tester.pumpAndSettle();
    expect(find.text('请填写完整的地址、端口和校验码'), findsOneWidget);
  });
}
