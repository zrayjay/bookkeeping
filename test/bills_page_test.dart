import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/features/bills/bills_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<InMemoryLedgerRepository> seedRepo() async {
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
        type: TransactionType.income,
        amountYuan: '100.00',
        accountId: 'alipay',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        occurredAt: DateTime(2026, 11, 21, 9),
      ),
    );
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '30.00',
        accountId: 'wechat',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        occurredAt: DateTime(2025, 6, 8, 8),
      ),
    );
    return repo;
  }

  Future<void> pumpBills(
    WidgetTester tester, {
    required InMemoryLedgerRepository repo,
    Size size = const Size(1080, 2400),
    double devicePixelRatio = 3,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          clockProvider.overrideWithValue(
            FixedClock(DateTime(2026, 12, 30, 9)),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const BillsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('bills page shows monthly bills by default', (tester) async {
    final repo = await seedRepo();
    await pumpBills(tester, repo: repo);

    expect(find.text('账单'), findsOneWidget);
    expect(find.text('年度账单'), findsNothing);
    expect(find.text('月账单'), findsOneWidget);
    expect(find.text('年账单'), findsOneWidget);
    expect(find.text('2026年'), findsOneWidget);
    expect(find.text('年结余'), findsOneWidget);
    expect(find.text('年收入'), findsOneWidget);
    expect(find.text('年支出'), findsOneWidget);
    expect(find.text('81.50'), findsWidgets);
    expect(find.text('100.00'), findsWidgets);
    expect(find.text('18.50'), findsWidgets);
    expect(find.text('月份'), findsOneWidget);
    expect(find.text('月收入'), findsOneWidget);
    expect(find.text('月支出'), findsOneWidget);
    expect(find.text('月结余'), findsOneWidget);
    expect(find.text('12月'), findsOneWidget);
    expect(find.text('11月'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('1月'), 240);
    expect(find.text('1月'), findsOneWidget);
    expect(find.text('总结余'), findsNothing);

    await tester.scrollUntilVisible(find.text('12月'), -240);
    await tester.tap(find.text('12月'));
    await tester.pumpAndSettle();
    // 点月份进入这个月的账单详情，不再跳回首页。
    expect(find.text('2026年12月账单'), findsOneWidget);
    expect(find.text('本月结余'), findsOneWidget);
  });

  testWidgets('tapping a month opens that month report', (tester) async {
    final repo = await seedRepo();
    await pumpBills(tester, repo: repo);

    await tester.tap(find.text('11月'));
    await tester.pumpAndSettle();

    expect(find.text('2026年11月账单'), findsOneWidget);
    expect(find.text('2026年12月账单'), findsNothing);
    final balance = tester.widget<Text>(
      find.byKey(const Key('report-balance')),
    );
    expect(balance.data, '100.00');

    // 返回后账单页还在原来的年份和范围。
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('2026年11月账单'), findsNothing);
    expect(find.text('账单'), findsOneWidget);
    expect(find.text('2026年'), findsOneWidget);
    expect(find.text('月账单'), findsOneWidget);
  });

  testWidgets('bills page can switch to annual bills and open a year', (
    tester,
  ) async {
    final repo = await seedRepo();
    await pumpBills(tester, repo: repo);

    await tester.tap(find.text('年账单'));
    await tester.pumpAndSettle();

    expect(find.text('总结余'), findsOneWidget);
    expect(find.text('总收入'), findsOneWidget);
    expect(find.text('总支出'), findsOneWidget);
    expect(find.text('51.50'), findsWidgets);
    expect(find.text('100.00'), findsWidgets);
    expect(find.text('48.50'), findsWidgets);
    expect(find.text('年份'), findsOneWidget);
    expect(find.text('年收入'), findsWidgets);
    expect(find.text('年支出'), findsWidgets);
    expect(find.text('年结余'), findsWidgets);
    expect(find.text('2026年'), findsOneWidget);
    expect(find.text('2025年'), findsOneWidget);
    expect(find.text('2024年'), findsNothing);
    expect(find.text('2020年'), findsNothing);
    await tester.scrollUntilVisible(find.text('年账单为自然年（1.1-12.31）'), 240);
    expect(find.text('年账单为自然年（1.1-12.31）'), findsOneWidget);
    expect(find.text('月份'), findsNothing);

    await tester.tap(find.text('2025年'));
    await tester.pumpAndSettle();
    expect(find.text('年结余'), findsOneWidget);
    expect(find.text('2025年'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('6月'), 240);
    expect(find.text('6月'), findsOneWidget);
    expect(find.text('30.00'), findsWidgets);
    expect(find.text('总结余'), findsNothing);
  });

  testWidgets('monthly year picker only lists years with ledger data', (
    tester,
  ) async {
    final repo = await seedRepo();
    await pumpBills(tester, repo: repo);

    await tester.tap(find.byKey(const Key('bills-year-picker')));
    await tester.pumpAndSettle();

    expect(find.text('选择年份'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('2024'), findsNothing);
    expect(find.text('2020'), findsNothing);

    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('2025年'), findsOneWidget);
    expect(find.text('年结余'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('6月'), 240);
    expect(find.text('6月'), findsOneWidget);
    expect(find.text('30.00'), findsWidgets);
  });

  testWidgets('empty ledger year picker still keeps the current year', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpBills(tester, repo: repo);

    await tester.tap(find.byKey(const Key('bills-year-picker')));
    await tester.pumpAndSettle();

    expect(find.text('选择年份'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsNothing);
    expect(find.text('2020'), findsNothing);
  });

  testWidgets(
    'bills page keeps zero months and hides amounts in privacy mode',
    (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await pumpBills(tester, repo: repo);

      expect(find.text('0.00'), findsWidgets);
      expect(find.text('12月'), findsOneWidget);

      await tester.tap(find.byKey(const Key('bills-privacy-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('****'), findsWidgets);
      expect(find.text('0.00'), findsNothing);

      await tester.tap(find.byKey(const Key('bills-privacy-toggle')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('年账单'));
      await tester.pumpAndSettle();
      expect(find.text('2026年'), findsOneWidget);
      expect(find.text('2025年'), findsNothing);
    },
  );

  testWidgets('bills page stays readable on a narrow screen', (tester) async {
    final repo = await seedRepo();
    await pumpBills(
      tester,
      repo: repo,
      size: const Size(320, 720),
      devicePixelRatio: 1,
    );

    expect(find.text('月账单'), findsOneWidget);
    expect(find.text('年结余'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('年账单'));
    await tester.pumpAndSettle();
    expect(find.text('总结余'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('年账单为自然年（1.1-12.31）'), 240);
    expect(find.text('年账单为自然年（1.1-12.31）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
