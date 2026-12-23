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
  testWidgets('analysis chart shows axis amounts and period details', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 9));
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18.50',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '6.00',
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '早餐',
        note: '',
        occurredAt: DateTime(2026, 11, 3, 8),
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

    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    expect(find.textContaining('月均'), findsOneWidget);
    expect(find.text('每月明细'), findsOneWidget);
    expect(find.text('12月'), findsWidgets);
    expect(find.text('11月'), findsWidgets);
    expect(find.text('18.50'), findsWidgets);
    expect(find.text('6.00'), findsWidgets);
    expect(find.textContaining('点选图表'), findsOneWidget);

    await tester.tap(find.text('11月').last);
    await tester.pumpAndSettle();
    expect(find.text('1 笔'), findsWidgets);

    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(find.textContaining('日均'), findsOneWidget);
    expect(find.text('有记账的日期'), findsOneWidget);
    expect(find.text('12/22'), findsWidgets);
  });
}
