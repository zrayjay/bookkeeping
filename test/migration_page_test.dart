import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/migration/ledger_backup.dart';
import 'package:bookkeeping/features/settings/migration_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBackupPicker implements BackupFilePicker {
  _FakeBackupPicker(this.bytes);

  final List<int> bytes;

  @override
  Future<PickedBackupFile?> pick() async {
    return PickedBackupFile(name: 'from-ios.json', bytes: bytes);
  }
}

void main() {
  testWidgets('migration page can preview a backup from another platform', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: FixedClock(DateTime(2026, 12, 23, 11)),
    ).call();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          backupFilePickerProvider.overrideWithValue(_FakeBackupPicker(exported.requireValue)),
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

    expect(find.text('手机之间可以直接迁移'), findsOneWidget);
    expect(find.text('发送到另一台手机'), findsOneWidget);
    expect(find.text('从另一台手机接收'), findsOneWidget);
    expect(find.textContaining('Android 和 iOS'), findsOneWidget);
    expect(find.textContaining('支付方式'), findsOneWidget);

    await tester.tap(find.text('选择备份文件'));
    await tester.pumpAndSettle();
    expect(find.text('from-ios.json'), findsOneWidget);
    expect(find.textContaining('支付方式 4 个'), findsOneWidget);
    expect(find.text('恢复这份备份'), findsOneWidget);
  });
}
