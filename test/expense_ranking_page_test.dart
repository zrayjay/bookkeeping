import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/features/bills/expense_ranking_page.dart';
import 'package:bookkeeping/features/bills/widgets/ranking_row.dart';
import 'package:bookkeeping/features/record/record_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 时钟停在 2026 年 12 月 30 日上午 9 点。
  final now = DateTime(2026, 12, 30, 9);

  /// 12 月支出，从大到小：商场 120.00、火锅 45.00、地铁 30.00、面馆 18.50、早餐 12.00。
  /// 另有一笔工资收入和一笔昨天的 88.00，都不该出现在 12 月的排行里。
  Future<InMemoryLedgerRepository> seedRepo({bool withBills = true}) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    if (!withBills) return repo;

    Future<void> add(
      TransactionType type,
      String amount,
      String category,
      String merchant,
      DateTime at,
    ) {
      return AddManualEntry(repo, FixedClock(now)).call(
        AddManualEntryCommand(
          type: type,
          amountYuan: amount,
          accountId: 'cash',
          categoryId: category,
          merchant: merchant,
          note: '',
          occurredAt: at,
        ),
      );
    }

    await add(
      TransactionType.expense,
      '30.00',
      'transport',
      '地铁',
      DateTime(2026, 12, 3, 8),
    );
    await add(
      TransactionType.expense,
      '18.50',
      'food',
      '面馆',
      DateTime(2026, 12, 22, 12),
    );
    await add(
      TransactionType.expense,
      '120.00',
      'shopping',
      '商场',
      DateTime(2026, 12, 10, 20),
    );
    await add(
      TransactionType.expense,
      '45.00',
      'food',
      '火锅',
      DateTime(2026, 12, 22, 19),
    );
    await add(
      TransactionType.expense,
      '12.00',
      'food',
      '早餐',
      DateTime(2026, 12, 25, 9),
    );
    await add(
      TransactionType.income,
      '10000.00',
      'salary',
      '工资',
      DateTime(2026, 12, 5, 9),
    );
    await add(
      TransactionType.expense,
      '88.00',
      'fun',
      '电影院',
      DateTime(2026, 11, 21, 9),
    );
    return repo;
  }

  Future<void> pumpRanking(
    WidgetTester tester, {
    required InMemoryLedgerRepository repo,
    DateTime? month,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          clockProvider.overrideWithValue(FixedClock(now)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ExpenseRankingPage(month: month ?? DateTime(2026, 12)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  /// 每一行从上到下的商户名。
  List<String> merchants(WidgetTester tester) => [
    for (final row in tester.widgetList<RankingRow>(find.byType(RankingRow)))
      row.transaction.merchant,
  ];

  testWidgets('lists every expense of the month from largest to smallest', (
    tester,
  ) async {
    final repo = await seedRepo();
    await pumpRanking(tester, repo: repo);

    expect(find.text('2026年12月支出排行'), findsOneWidget);
    expect(merchants(tester), ['商场', '火锅', '地铁', '面馆', '早餐']);
    // 每行：名次、商户、分类和几号、金额。
    expect(textOf(tester, 'ranking-row-0-rank'), '1');
    expect(textOf(tester, 'ranking-row-0-note'), '购物 · 10日');
    expect(textOf(tester, 'ranking-row-0-amount'), '−120.00');
    expect(textOf(tester, 'ranking-row-4-rank'), '5');
    expect(textOf(tester, 'ranking-row-4-note'), '餐饮 · 25日');
    expect(textOf(tester, 'ranking-row-4-amount'), '−12.00');
    // 别的月份和收入不在里面。
    expect(find.text('电影院'), findsNothing);
    expect(find.text('工资'), findsNothing);
    expect(find.text('10000.00'), findsNothing);
    expect(find.byType(RankingRow), findsNWidgets(5));
  });

  testWidgets('another month shows that month in the title', (tester) async {
    final repo = await seedRepo();
    await pumpRanking(tester, repo: repo, month: DateTime(2026, 11, 17));

    expect(find.text('2026年11月支出排行'), findsOneWidget);
    expect(textOf(tester, 'ranking-row-0-merchant'), '电影院');
  });

  testWidgets('a month without expenses shows an empty state', (tester) async {
    final repo = await seedRepo(withBills: false);
    await pumpRanking(tester, repo: repo);

    expect(find.text('2026年12月支出排行'), findsOneWidget);
    expect(find.text('本月还没有支出'), findsOneWidget);
    expect(find.byType(RankingRow), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('privacy mode masks every amount', (tester) async {
    final repo = await seedRepo();
    await pumpRanking(tester, repo: repo);

    await tester.tap(find.byKey(const Key('ranking-privacy-toggle')));
    await tester.pumpAndSettle();

    expect(textOf(tester, 'ranking-row-0-amount'), '−****');
    expect(textOf(tester, 'ranking-row-4-amount'), '−****');
    expect(find.text('120.00'), findsNothing);
    expect(find.text('12.00'), findsNothing);
    // 商户、分类和名次照常显示。
    expect(textOf(tester, 'ranking-row-0-merchant'), '商场');
    expect(textOf(tester, 'ranking-row-0-rank'), '1');
  });

  testWidgets('tapping a row opens the bill for editing', (tester) async {
    final repo = await seedRepo();
    await pumpRanking(tester, repo: repo);

    await tester.tap(find.byKey(const Key('ranking-row-2')));
    await tester.pumpAndSettle();

    expect(find.byType(RecordPage), findsOneWidget);
    expect(find.text('30.00'), findsOneWidget);
    expect(find.text('地铁'), findsOneWidget);
  });
}
