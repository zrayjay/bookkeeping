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
  testWidgets('analysis chart shows axis amounts and period details', (
    tester,
  ) async {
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
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '4.00',
        accountId: 'cash',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        occurredAt: DateTime(2026, 12, 21, 9),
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

    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    expect(find.textContaining('月均'), findsOneWidget);
    expect(find.text('每月明细'), findsOneWidget);
    expect(find.text('12月'), findsWidgets);
    expect(find.text('11月'), findsWidgets);
    expect(find.text('22.50'), findsWidgets);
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

    await tester.scrollUntilVisible(find.text('分类占比'), 240);
    await tester.pumpAndSettle();
    expect(find.text('分类占比'), findsOneWidget);
    expect(find.byKey(const Key('category-share-chart')), findsOneWidget);
    expect(find.text('餐饮'), findsWidgets);
    expect(find.text('交通'), findsWidgets);
    expect(find.text('82.2%'), findsWidgets);
    expect(find.text('17.8%'), findsWidgets);

    await tester.tap(find.text('交通').last);
    await tester.pumpAndSettle();
    expect(find.text('17.8%'), findsWidgets);
    expect(find.text('4.00'), findsWidgets);
  });

  testWidgets('analysis page can filter by month category and account', (
    tester,
  ) async {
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
        amountYuan: '4.00',
        accountId: 'wechat',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        occurredAt: DateTime(2026, 12, 21, 9),
      ),
    );
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '6.00',
        accountId: 'cash',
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
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('charts-month-filter')), findsOneWidget);
    expect(find.text('分类'), findsOneWidget);
    expect(find.text('支付方式'), findsOneWidget);

    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(find.text('12/22'), findsWidgets);
    expect(find.text('18.50'), findsWidgets);

    await tester.tap(find.text('分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交通').last);
    await tester.pumpAndSettle();
    expect(find.text('这段时间支出'), findsOneWidget);
    expect(find.text('4.00'), findsWidgets);
    expect(find.text('18.50'), findsNothing);
    expect(find.text('地铁'), findsNothing);

    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('18.50'), findsWidgets);

    await tester.tap(find.text('支付方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('微信').last);
    await tester.pumpAndSettle();
    expect(find.text('4.00'), findsWidgets);
    expect(find.text('18.50'), findsNothing);

    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('charts-month-filter')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListWheelScrollView).last,
      const Offset(0, 42),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('11/3'), findsWidgets);
    expect(find.text('6.00'), findsWidgets);
    expect(find.text('12/22'), findsNothing);
  });

  testWidgets('analysis time chip follows week month and year range', (
    tester,
  ) async {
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
        accountId: 'cash',
        categoryId: 'food',
        merchant: '早餐',
        note: '',
        occurredAt: DateTime(2025, 11, 3, 8),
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
    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    expect(find.text('每月明细'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('charts-month-filter')),
        matching: find.text('2026年'),
      ),
      findsOneWidget,
    );
    expect(find.text('2026年12月'), findsNothing);

    await tester.tap(find.byKey(const Key('charts-month-filter')));
    await tester.pumpAndSettle();
    expect(find.text('选择年份'), findsOneWidget);
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('charts-month-filter')),
        matching: find.text('2025年'),
      ),
      findsOneWidget,
    );
    expect(find.text('6.00'), findsWidgets);
    expect(find.text('18.50'), findsNothing);

    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('charts-month-filter')),
        matching: find.text('2025年12月'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('charts-month-filter')),
        matching: find.text('近7天'),
      ),
      findsOneWidget,
    );
    expect(find.text('2025年12月'), findsNothing);
    expect(find.text('2025年'), findsNothing);

    await tester.tap(find.text('年'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('charts-month-filter')),
        matching: find.text('2025年'),
      ),
      findsOneWidget,
    );
    expect(find.text('近7天'), findsNothing);
  });

  testWidgets('tapping home expense or income opens analysis for that month', (
    tester,
  ) async {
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
        amountYuan: '20.00',
        accountId: 'cash',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        occurredAt: DateTime(2026, 12, 20, 9),
      ),
    );
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '6.00',
        accountId: 'cash',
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
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('支出'));
    await tester.pumpAndSettle();
    expect(find.text('分析'), findsWidgets);
    expect(find.text('这段时间支出'), findsOneWidget);
    expect(find.text('有记账的日期'), findsOneWidget);
    expect(find.text('12/22'), findsWidgets);
    expect(find.text('18.50'), findsWidgets);
    expect(find.text('11/3'), findsNothing);

    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(find.text('这段时间收入'), findsOneWidget);
    expect(find.text('有记账的日期'), findsOneWidget);
    expect(find.text('12/20'), findsWidgets);
    expect(find.text('20.00'), findsWidgets);
    expect(find.text('18.50'), findsNothing);
  });

  testWidgets(
    'category pie chart stays clear of the tab bar on a phone viewport',
    (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      final clock = FixedClock(DateTime(2026, 12, 23, 9));
      for (final entry in [
        ('food', '18.50'),
        ('transport', '6.00'),
        ('daily', '4.20'),
        ('fun', '3.10'),
        ('housing', '2.00'),
        ('other', '1.50'),
      ]) {
        await AddManualEntry(repo, clock).call(
          AddManualEntryCommand(
            type: TransactionType.expense,
            amountYuan: entry.$2,
            accountId: 'cash',
            categoryId: entry.$1,
            merchant: entry.$1,
            note: '',
            occurredAt: DateTime(2026, 12, 20, 12),
          ),
        );
      }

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
            budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          ],
          child: const BookkeepingApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('分析'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('分类占比'), 280);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('分类占比'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('category-share-card')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('分类占比'));
      await tester.pumpAndSettle();

      final chart = tester.getRect(
        find.byKey(const Key('category-share-chart')),
      );
      final card = tester.getRect(find.byKey(const Key('category-share-card')));
      final headerBottom = tester.getRect(find.text('年')).bottom;
      final tabTop = tester.getRect(find.text('分析').last).top;
      final viewHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;

      expect(chart.top, greaterThan(headerBottom));
      expect(chart.bottom, lessThan(tabTop));
      expect(chart.height, greaterThan(140));
      expect(card.bottom, lessThan(tabTop));
      expect(card.bottom, lessThan(viewHeight));
      expect(find.text('居住'), findsOneWidget);
      expect(tester.getRect(find.text('居住')).bottom, lessThan(tabTop));

      final otherRow = tester.getRect(find.text('其他').last);
      expect(otherRow.top, greaterThanOrEqualTo(chart.bottom));
      expect(find.text('分类占比'), findsOneWidget);
      expect(tester.getRect(find.text('分类占比')).top, greaterThan(headerBottom));
    },
  );

  testWidgets('privacy toggle hides analysis amounts until turned off', (
    tester,
  ) async {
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
        amountYuan: '4.00',
        accountId: 'cash',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        occurredAt: DateTime(2026, 12, 21, 9),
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
    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('analysis-privacy-toggle')), findsOneWidget);
    expect(find.text('22.50'), findsWidgets);

    await tester.tap(find.byKey(const Key('analysis-privacy-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('****'), findsWidgets);
    expect(find.text('22.50'), findsNothing);
    expect(find.text('18.50'), findsNothing);

    await tester.tap(find.byKey(const Key('analysis-privacy-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('22.50'), findsWidgets);
    expect(find.text('****'), findsNothing);
  });
}
