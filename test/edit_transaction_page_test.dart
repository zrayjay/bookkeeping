import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tapping a ledger row opens editor and saves changes', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '午餐馆',
        note: '',
        occurredAt: DateTime(2026, 12, 23, 12),
      ),
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('午餐馆'));
    await tester.pumpAndSettle();
    expect(find.text('修改账单'), findsOneWidget);
    expect(find.text('保存修改'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '19.80');
    await tester.ensureVisible(find.text('交通'));
    await tester.tap(find.text('交通'));
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();

    expect(find.text('修改账单'), findsNothing);
    expect(find.text('午餐馆'), findsOneWidget);
    expect(find.text('交通'), findsOneWidget);
    expect(find.text('−19.80'), findsOneWidget);

    final saved = (await repo.listTransactions()).single;
    expect(saved.amount.fen, 1980);
    expect(saved.categoryId, 'transport');
  });

  testWidgets('editing a bill can change its type from expense to income', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '午餐馆',
        note: '',
        occurredAt: DateTime(2026, 12, 23, 12),
      ),
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('午餐馆'));
    await tester.pumpAndSettle();
    expect(find.text('修改账单'), findsOneWidget);
    expect(find.text('支出'), findsWidgets);
    expect(find.text('收入'), findsOneWidget);
    expect(find.text('转账'), findsOneWidget);

    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('工资'));
    await tester.tap(find.text('工资'));
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();

    expect(find.text('修改账单'), findsNothing);
    expect(find.text('+12.00'), findsOneWidget);

    final saved = (await repo.listTransactions()).single;
    expect(saved.type, TransactionType.income);
    expect(saved.categoryId, 'salary');
  });

  testWidgets('changing expense to income does not silently keep or replace category', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12.00',
        accountId: 'cash',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        occurredAt: DateTime(2026, 12, 23, 12),
      ),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('地铁'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();

    expect(find.text('修改账单'), findsOneWidget);
    expect(find.text('请选择分类'), findsOneWidget);
    expect(
      tester.getRect(find.text('请选择分类')).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('保存修改')).top),
    );
    final saved = (await repo.listTransactions()).single;
    expect(saved.type, TransactionType.expense);
    expect(saved.categoryId, 'transport');
  });
}
