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
  testWidgets('assets page shows balances, budget remainder and annual bills', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final budget = InMemoryBudgetStore();
    await budget.saveMonthlyFen(180000);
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
        type: TransactionType.income,
        amountYuan: '100.00',
        accountId: 'alipay',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        occurredAt: DateTime(2026, 12, 21, 9),
      ),
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(budget),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();

    expect(find.text('资产'), findsWidgets);
    expect(find.text('管理支付方式'), findsOneWidget);
    expect(find.text('净资产'), findsOneWidget);
    expect(find.text('当前所有支付账户余额合计'), findsOneWidget);
    expect(find.text('81.50'), findsWidgets);
    expect(find.text('微信'), findsOneWidget);
    expect(find.text('支付宝'), findsOneWidget);
    expect(find.byKey(const ValueKey('account-brand-wechat')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-brand-alipay')), findsOneWidget);
    expect(find.text('现金'), findsOneWidget);
    expect(find.text('银行卡'), findsOneWidget);
    expect(find.text('0.00'), findsWidgets);
    expect(find.text('-18.50'), findsOneWidget);
    expect(find.text('100.00'), findsOneWidget);
    expect(find.text('本月预算'), findsOneWidget);
    expect(find.text('已使用'), findsOneWidget);
    expect(find.text('18.50'), findsWidgets);
    expect(find.text('1800.00'), findsOneWidget);
    expect(find.text('剩余预算 1781.50'), findsOneWidget);
    expect(find.text('查看账单'), findsOneWidget);

    await tester.tap(find.text('管理支付方式'));
    await tester.pumpAndSettle();
    expect(find.text('支付方式'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('调整'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('查看账单'), 240);
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看账单'));
    await tester.pumpAndSettle();
    expect(find.text('账单'), findsOneWidget);
    expect(find.text('月账单'), findsOneWidget);
    expect(find.text('年账单'), findsOneWidget);
  });

  testWidgets('privacy toggle hides asset amounts until turned off', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final budget = InMemoryBudgetStore();
    await budget.saveMonthlyFen(180000);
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
        type: TransactionType.income,
        amountYuan: '100.00',
        accountId: 'alipay',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        occurredAt: DateTime(2026, 12, 21, 9),
      ),
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(budget),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('assets-privacy-toggle')), findsOneWidget);
    expect(find.text('81.50'), findsWidgets);

    await tester.tap(find.byKey(const Key('assets-privacy-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('****'), findsWidgets);
    expect(find.text('81.50'), findsNothing);
    expect(find.text('100.00'), findsNothing);
    expect(find.text('1800.00'), findsNothing);

    await tester.tap(find.byKey(const Key('assets-privacy-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('81.50'), findsWidgets);
    expect(find.text('****'), findsNothing);
  });

  testWidgets('assets page shows overspend state from actual budget usage', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final budget = InMemoryBudgetStore();
    await budget.saveMonthlyFen(1000);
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(budget),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();

    expect(find.text('已超支 8.50'), findsOneWidget);
    expect(find.text('-18.50'), findsWidgets);
  });
}
