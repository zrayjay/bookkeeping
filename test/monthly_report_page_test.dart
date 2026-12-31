import 'package:bookkeeping/app/di/providers.dart';
import 'dart:math' as math;

import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/ledger_charts.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/features/bills/monthly_report_page.dart';
import 'package:bookkeeping/features/record/record_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 第一次读流水失败，重试之后恢复。
class _FlakyRepository extends InMemoryLedgerRepository {
  int failures = 1;

  @override
  Future<List<LedgerTransaction>> listTransactions({
    DateTime? from,
    DateTime? to,
  }) async {
    if (failures > 0) {
      failures -= 1;
      throw StateError('账本读取失败');
    }
    return super.listTransactions(from: from, to: to);
  }
}

void main() {
  // 时钟停在 2026 年 12 月 30 日上午 9 点。
  final now = DateTime(2026, 12, 30, 9);

  Future<void> add(
    InMemoryLedgerRepository repo, {
    required TransactionType type,
    required String amount,
    required String category,
    required String merchant,
    required DateTime at,
  }) async {
    await AddManualEntry(repo, FixedClock(now)).call(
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

  /// 第一笔账在 2026 年 11 月。
  ///
  /// 12 月：收入 10000.00、支出 48.50（交通 30.00 + 餐饮 18.50）。
  /// 11 月：收入 100.00、支出 40.00。
  Future<InMemoryLedgerRepository> seedRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await add(
      repo,
      type: TransactionType.income,
      amount: '10000.00',
      category: 'salary',
      merchant: '工资',
      at: DateTime(2026, 12, 5, 9),
    );
    await add(
      repo,
      type: TransactionType.expense,
      amount: '30.00',
      category: 'transport',
      merchant: '地铁',
      at: DateTime(2026, 12, 3, 8),
    );
    await add(
      repo,
      type: TransactionType.expense,
      amount: '18.50',
      category: 'food',
      merchant: '面馆',
      at: DateTime(2026, 12, 22, 12),
    );
    await add(
      repo,
      type: TransactionType.income,
      amount: '100.00',
      category: 'salary',
      merchant: '工资',
      at: DateTime(2026, 11, 21, 9),
    );
    await add(
      repo,
      type: TransactionType.expense,
      amount: '40.00',
      category: 'daily',
      merchant: '超市',
      at: DateTime(2026, 11, 2, 18),
    );
    return repo;
  }

  Future<void> pumpReport(
    WidgetTester tester, {
    required InMemoryLedgerRepository repo,
    DateTime? month,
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
          clockProvider.overrideWithValue(FixedClock(now)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: MonthlyReportPage(month: month ?? DateTime(2026, 12)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  IconButton stepButton(WidgetTester tester, String key) =>
      tester.widget<IconButton>(find.byKey(Key(key)));

  testWidgets(
    'shows the title, balance, the income and expense bar, and last month balance',
    (tester) async {
      final repo = await seedRepo();
      await pumpReport(tester, repo: repo);

      expect(find.text('2026年12月账单'), findsOneWidget);
      expect(find.text('本月结余'), findsOneWidget);
      expect(textOf(tester, 'report-balance'), '9951.50');
      expect(find.text('收入'), findsOneWidget);
      expect(textOf(tester, 'report-income-share'), '99.5%');
      expect(textOf(tester, 'report-income-amount'), '10000.00');
      expect(find.text('支出'), findsOneWidget);
      expect(textOf(tester, 'report-expense-share'), '0.5%');
      expect(textOf(tester, 'report-expense-amount'), '48.50');
      expect(find.text('上月结余'), findsOneWidget);
      expect(textOf(tester, 'report-previous-balance'), '60.00');

      // 统计条：收入在左、支出在右；支出不到最窄 3pt，按最窄画。
      final bar = tester.getRect(find.byKey(const Key('report-stat-bar')));
      final income = tester.getRect(
        find.byKey(const Key('report-stat-segment-0')),
      );
      final expense = tester.getRect(
        find.byKey(const Key('report-stat-segment-1')),
      );
      expect(income.left, bar.left);
      expect(expense.right, bar.right);
      expect(income.right, lessThan(expense.left));
      expect(expense.width, 3);
      expect(income.height, 8);
    },
  );

  testWidgets('the bar splits by share of income plus expense', (tester) async {
    final repo = await seedRepo();
    await pumpReport(tester, repo: repo, month: DateTime(2026, 11));

    expect(find.text('2026年11月账单'), findsOneWidget);
    expect(textOf(tester, 'report-balance'), '60.00');
    expect(textOf(tester, 'report-income-share'), '71.4%');
    expect(textOf(tester, 'report-expense-share'), '28.6%');
    expect(textOf(tester, 'report-previous-balance'), '0.00');

    // 去掉中间 2pt 的间隔，两段的宽度比就是 100.00 : 40.00。
    final income = tester
        .getSize(find.byKey(const Key('report-stat-segment-0')))
        .width;
    final expense = tester
        .getSize(find.byKey(const Key('report-stat-segment-1')))
        .width;
    expect(income / (income + expense), closeTo(100 / 140, 0.01));
  });

  testWidgets('steps to the next or previous month and greys out at the ends', (
    tester,
  ) async {
    final repo = await seedRepo();
    await pumpReport(tester, repo: repo);

    // 本月：往前可以到第一笔账所在的 11 月，往后到头了。
    expect(stepButton(tester, 'report-step-prev').onPressed, isNotNull);
    expect(stepButton(tester, 'report-step-next').onPressed, isNull);
    await tester.tap(find.byKey(const Key('report-step-next')));
    await tester.pumpAndSettle();
    expect(find.text('2026年12月账单'), findsOneWidget);

    await tester.tap(find.byKey(const Key('report-step-prev')));
    await tester.pumpAndSettle();
    expect(find.text('2026年12月账单'), findsNothing);
    expect(find.text('2026年11月账单'), findsOneWidget);
    expect(textOf(tester, 'report-balance'), '60.00');
    expect(textOf(tester, 'report-previous-balance'), '0.00');
    expect(stepButton(tester, 'report-step-prev').onPressed, isNull);
    expect(stepButton(tester, 'report-step-next').onPressed, isNotNull);

    // 再往前已经到头，点了也不动。
    await tester.tap(find.byKey(const Key('report-step-prev')));
    await tester.pumpAndSettle();
    expect(find.text('2026年11月账单'), findsOneWidget);

    await tester.tap(find.byKey(const Key('report-step-next')));
    await tester.pumpAndSettle();
    expect(find.text('2026年12月账单'), findsOneWidget);
    expect(textOf(tester, 'report-balance'), '9951.50');
  });

  testWidgets('masks every amount in privacy mode', (tester) async {
    final repo = await seedRepo();
    await pumpReport(tester, repo: repo);

    await tester.tap(find.byKey(const Key('report-privacy-toggle')));
    await tester.pumpAndSettle();

    expect(textOf(tester, 'report-balance'), '****');
    expect(textOf(tester, 'report-income-amount'), '****');
    expect(textOf(tester, 'report-expense-amount'), '****');
    expect(textOf(tester, 'report-previous-balance'), '****');
    expect(find.text('9951.50'), findsNothing);
    expect(find.text('10000.00'), findsNothing);
    expect(find.text('48.50'), findsNothing);
    expect(find.text('60.00'), findsNothing);

    await tester.tap(find.byKey(const Key('report-privacy-toggle')));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'report-balance'), '9951.50');
  });

  testWidgets('an empty month shows zeros without errors', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpReport(tester, repo: repo);

    expect(find.text('2026年12月账单'), findsOneWidget);
    expect(textOf(tester, 'report-balance'), '0.00');
    expect(textOf(tester, 'report-income-amount'), '0.00');
    expect(textOf(tester, 'report-expense-amount'), '0.00');
    expect(textOf(tester, 'report-previous-balance'), '0.00');
    expect(textOf(tester, 'report-income-share'), '0.0%');
    expect(find.byKey(const Key('report-stat-segment-0')), findsNothing);
    // 没有账：往前到头，往后也到头。
    expect(stepButton(tester, 'report-step-prev').onPressed, isNull);
    expect(stepButton(tester, 'report-step-next').onPressed, isNull);
    // 整月没账：收入板块也是空态。
    await tester.scrollUntilVisible(
      find.byKey(const Key('report-income')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(textOf(tester, 'report-income-total'), '0.00');
    expect(find.text('本月还没有收入'), findsOneWidget);
    expect(find.text('月收入对比'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a negative balance is shown as a negative number', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await add(
      repo,
      type: TransactionType.expense,
      amount: '18.50',
      category: 'food',
      merchant: '面馆',
      at: DateTime(2026, 12, 22, 12),
    );
    await pumpReport(tester, repo: repo);

    expect(textOf(tester, 'report-balance'), '-18.50');
    expect(textOf(tester, 'report-income-share'), '0.0%');
    expect(textOf(tester, 'report-expense-share'), '100.0%');
    final income = find.byKey(const Key('report-stat-segment-0'));
    final expense = find.byKey(const Key('report-stat-segment-1'));
    expect(income, findsNothing);
    expect(
      tester.getSize(expense).width,
      tester.getSize(find.byKey(const Key('report-stat-bar'))).width,
    );
  });

  testWidgets('shows the error with retry when the ledger fails to load', (
    tester,
  ) async {
    final repo = _FlakyRepository();
    await repo.ensureSeeded();

    await pumpReport(tester, repo: repo);

    expect(find.text('加载失败'), findsOneWidget);
    expect(find.text('Bad state: 账本读取失败'), findsOneWidget);
    expect(find.text('本月结余'), findsNothing);
    expect(stepButton(tester, 'report-step-prev').onPressed, isNull);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.text('加载失败'), findsNothing);
    expect(textOf(tester, 'report-balance'), '0.00');
  });

  testWidgets('stays readable on a narrow screen', (tester) async {
    final repo = await seedRepo();
    await pumpReport(
      tester,
      repo: repo,
      size: const Size(320, 720),
      devicePixelRatio: 1,
    );

    expect(find.text('2026年12月账单'), findsOneWidget);
    expect(find.text('上月结余'), findsOneWidget);
    // 窄屏上标题不会把箭头和隐私按钮挤出屏幕。
    final title = tester.getRect(find.text('2026年12月账单'));
    final prev = tester.getRect(find.byKey(const Key('report-step-prev')));
    final next = tester.getRect(find.byKey(const Key('report-step-next')));
    final privacy = tester.getRect(
      find.byKey(const Key('report-privacy-toggle')),
    );
    expect(prev.right, lessThanOrEqualTo(title.left));
    expect(title.right, lessThanOrEqualTo(next.left));
    expect(next.right, lessThanOrEqualTo(privacy.left));
    expect(tester.takeException(), isNull);
  });

  /// 支出多的一个月：5 笔支出，够排行的前三名之外还有账。
  ///
  /// 12 月支出：购物 120.00、餐饮 75.50（45.00 + 18.50 + 12.00）、交通 30.00，合计 225.50。
  Future<InMemoryLedgerRepository> seedBusyRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    Future<void> expense(
      String amount,
      String category,
      String merchant,
      DateTime at,
    ) => add(
      repo,
      type: TransactionType.expense,
      amount: amount,
      category: category,
      merchant: merchant,
      at: at,
    );

    await expense('30.00', 'transport', '地铁', DateTime(2026, 12, 3, 8));
    await expense('18.50', 'food', '面馆', DateTime(2026, 12, 22, 12));
    await expense('120.00', 'shopping', '商场', DateTime(2026, 12, 10, 20));
    await expense('45.00', 'food', '火锅', DateTime(2026, 12, 22, 19));
    await expense('12.00', 'food', '早餐', DateTime(2026, 12, 25, 9));
    return repo;
  }

  /// 把 [finder] 滚进屏幕。页面是一长串板块，下面的板块要先滚到才建得出来。
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  /// 点扇形图上第 [index] 段的中间，选中它。[fen] 是各段金额（分），按从大到小。
  Future<void> tapDonutSlice(
    WidgetTester tester,
    int index,
    List<int> fen,
  ) async {
    final rect = tester.getRect(find.byKey(const Key('report-expense-donut')));
    final ring = ShareChartPainter.ringRect(rect.size);
    final total = fen.fold<int>(0, (sum, value) => sum + value);
    // 第一段从正上方开始，顺时针排。
    var start = -math.pi / 2;
    for (var i = 0; i < index; i++) {
      start += math.pi * 2 * fen[i] / total;
    }
    final angle = start + math.pi * fen[index] / total;
    final point =
        ring.center +
        Offset(math.cos(angle), math.sin(angle)) * (ring.width / 2);
    await tester.tapAt(rect.topLeft + point);
    await tester.pumpAndSettle();
  }

  /// 扇形图中间显示的文字。
  void expectDonutText(WidgetTester tester, String text) {
    expect(
      find.descendant(
        of: find.byKey(const Key('report-expense-donut')),
        matching: find.text(text),
      ),
      findsOneWidget,
    );
  }

  Color rowBackground(WidgetTester tester, String key) =>
      tester.widget<Material>(find.byKey(Key(key))).color!;

  testWidgets(
    'expense breakdown lists every category with its share and amount',
    (tester) async {
      final repo = await seedBusyRepo();
      await pumpReport(tester, repo: repo);

      expect(find.text('支出构成'), findsOneWidget);
      // 扇形图中间是本月支出合计，和概览里的支出对得上。
      expectDonutText(tester, '支出合计');
      expectDonutText(tester, '225.50');
      expectDonutText(tester, '3 个分类');
      expect(textOf(tester, 'report-expense-amount'), '225.50');

      // 分类从大到小：类别名、占比、金额。
      expect(
        [
          for (var i = 0; i < 3; i++) ...[
            textOf(tester, 'report-expense-category-$i-name'),
            textOf(tester, 'report-expense-category-$i-share'),
            textOf(tester, 'report-expense-category-$i-amount'),
          ],
        ],
        [
          '购物',
          '53.2%',
          '120.00',
          '餐饮',
          '33.5%',
          '75.50',
          '交通',
          '13.3%',
          '30.00',
        ],
      );
      expect(find.byKey(const Key('report-expense-category-3')), findsNothing);

      // 默认没有选中哪个分类。
      expect(
        rowBackground(tester, 'report-expense-category-0'),
        Colors.transparent,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tapping a category row or a donut slice selects the category', (
    tester,
  ) async {
    final repo = await seedBusyRepo();
    await pumpReport(tester, repo: repo);

    // 点列表第一行：这一行高亮，扇形图中间换成这个分类。
    await tester.tap(find.byKey(const Key('report-expense-category-0')));
    await tester.pumpAndSettle();
    expectDonutText(tester, '购物');
    expectDonutText(tester, '53.2%');
    expectDonutText(tester, '120.00');
    expect(
      rowBackground(tester, 'report-expense-category-0'),
      AppTheme.primarySoft,
    );
    expect(
      rowBackground(tester, 'report-expense-category-1'),
      Colors.transparent,
    );

    // 点扇形图的第二段（餐饮）：换成餐饮高亮，列表跟着高亮。
    await tapDonutSlice(tester, 1, [12000, 7550, 3000]);
    expectDonutText(tester, '餐饮');
    expectDonutText(tester, '33.5%');
    expectDonutText(tester, '75.50');
    expect(
      rowBackground(tester, 'report-expense-category-0'),
      Colors.transparent,
    );
    expect(
      rowBackground(tester, 'report-expense-category-1'),
      AppTheme.primarySoft,
    );

    // 再点一次选中的行：取消选中，回到合计。
    await tester.tap(find.byKey(const Key('report-expense-category-1')));
    await tester.pumpAndSettle();
    expectDonutText(tester, '支出合计');
    expectDonutText(tester, '225.50');
    expect(
      rowBackground(tester, 'report-expense-category-1'),
      Colors.transparent,
    );
  });

  testWidgets(
    'expense ranking shows the top three and 查看更多 opens the full list',
    (tester) async {
      final repo = await seedBusyRepo();
      await pumpReport(tester, repo: repo);
      await reveal(tester, find.text('支出排行'));

      expect(find.text('支出排行'), findsOneWidget);
      // 前三名：金额从大到小，后面带分类和几号。
      expect(
        [
          for (var i = 0; i < 3; i++)
            textOf(tester, 'report-ranking-row-$i-merchant'),
        ],
        ['商场', '火锅', '地铁'],
      );
      expect(textOf(tester, 'report-ranking-row-1-note'), '餐饮 · 22日');
      expect(textOf(tester, 'report-ranking-row-1-amount'), '−45.00');
      expect(find.byKey(const Key('report-ranking-row-3')), findsNothing);

      await tester.tap(find.byKey(const Key('report-ranking-more')));
      await tester.pumpAndSettle();
      expect(find.text('2026年12月支出排行'), findsOneWidget);
      expect(find.text('商场'), findsOneWidget);
      expect(find.text('早餐'), findsOneWidget);
      expect(find.text('查看更多'), findsNothing);

      // 回来还是这个月的详情。
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('2026年12月账单'), findsOneWidget);
    },
  );

  testWidgets('three expenses or fewer are all shown without 查看更多', (
    tester,
  ) async {
    final repo = await seedRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出排行'));

    expect(
      [
        for (var i = 0; i < 2; i++)
          textOf(tester, 'report-ranking-row-$i-merchant'),
      ],
      ['地铁', '面馆'],
    );
    expect(find.byKey(const Key('report-ranking-row-2')), findsNothing);
    expect(find.text('查看更多'), findsNothing);
  });

  testWidgets('tapping a ranking row opens the bill for editing', (
    tester,
  ) async {
    final repo = await seedBusyRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出排行'));

    await tester.tap(find.byKey(const Key('report-ranking-row-1')));
    await tester.pumpAndSettle();

    expect(find.byType(RecordPage), findsOneWidget);
    expect(find.text('45.00'), findsOneWidget);
    expect(find.text('火锅'), findsOneWidget);
  });

  testWidgets(
    'a month without expenses shows an empty state instead of the breakdown',
    (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await pumpReport(tester, repo: repo);

      expect(find.text('本月还没有支出'), findsOneWidget);
      expect(find.byKey(const Key('report-expense-donut')), findsNothing);
      expect(find.text('查看更多'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('privacy mode masks the amounts on the breakdown', (
    tester,
  ) async {
    final repo = await seedBusyRepo();
    await pumpReport(tester, repo: repo);

    await tester.tap(find.byKey(const Key('report-privacy-toggle')));
    await tester.pumpAndSettle();

    // 金额打码，占比照常显示。
    expectDonutText(tester, '****');
    expect(textOf(tester, 'report-expense-category-0-amount'), '****');
    expect(textOf(tester, 'report-expense-category-0-share'), '53.2%');
    expect(find.text('225.50'), findsNothing);
    expect(find.text('120.00'), findsNothing);

    await reveal(tester, find.text('支出排行'));
    // 支出前面的负号照常显示，和首页一样。
    expect(textOf(tester, 'report-ranking-row-0-amount'), '−****');
    expect(find.text('120.00'), findsNothing);
  });

  /// 支出多、日子也分散的两个月，用来测支出趋势和月支出对比。
  ///
  /// 12 月支出 234.50，共 7 笔；22 日一天 4 笔共 72.50，是花得最多的一天。
  /// 分类：购物 120.00、餐饮 75.50、交通 37.00、日用 2.00。
  /// 11 月支出 120.00：日用 40.00、交通 50.00、餐饮 30.00。
  Future<InMemoryLedgerRepository> seedTrendRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    Future<void> expense(
      String amount,
      String category,
      String merchant,
      DateTime at,
    ) => add(
      repo,
      type: TransactionType.expense,
      amount: amount,
      category: category,
      merchant: merchant,
      at: at,
    );

    await expense('30.00', 'transport', '地铁', DateTime(2026, 12, 3, 8));
    await expense('120.00', 'shopping', '商场', DateTime(2026, 12, 10, 20));
    await expense('18.50', 'food', '面馆', DateTime(2026, 12, 22, 12));
    await expense('45.00', 'food', '火锅', DateTime(2026, 12, 22, 19));
    await expense('7.00', 'transport', '打车', DateTime(2026, 12, 22, 21));
    await expense('2.00', 'daily', '水', DateTime(2026, 12, 22, 22));
    await expense('12.00', 'food', '早餐', DateTime(2026, 12, 25, 9));
    await expense('40.00', 'daily', '超市', DateTime(2026, 11, 2, 18));
    await expense('50.00', 'transport', '地铁', DateTime(2026, 11, 5, 8));
    await expense('30.00', 'food', '火锅', DateTime(2026, 11, 18, 19));
    return repo;
  }

  TrendChart trendChart(WidgetTester tester) =>
      tester.widget<TrendChart>(find.byType(TrendChart));

  /// 点支出趋势折线图上 [day] 号的位置。
  Future<void> tapTrendDay(WidgetTester tester, int day) async {
    final rect = tester.getRect(find.byKey(const Key('report-trend-chart')));
    final plot = TrendLinePainter.plotRect(rect.size);
    final count = trendChart(tester).points.length;
    final dx = plot.left + plot.width * (day - 1) / (count - 1);
    await tester.tapAt(rect.topLeft + Offset(dx, rect.height / 2));
    await tester.pumpAndSettle();
  }

  BarChart expenseBars(WidgetTester tester) =>
      tester.widget<BarChart>(find.byKey(const Key('report-compare-bars')));

  /// 点月支出对比里第 [index] 根柱。
  Future<void> tapBar(WidgetTester tester, int index) async {
    final rect = tester.getRect(find.byKey(const Key('report-compare-bars')));
    final count = expenseBars(tester).bars.length;
    await tester.tapAt(
      rect.topLeft + BarChartPainter.barCenter(index, count, rect.size),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('expense trend shows the peak day, the average and the total', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出趋势'));

    // 单日最高是 10 日那一笔 120.00。
    expect(textOf(tester, 'report-trend-peak'), '120.00');
    expect(textOf(tester, 'report-trend-peak-hint'), '10日');
    // 234.50 ÷ 30 天 = 7.82。
    expect(textOf(tester, 'report-trend-average'), '7.82');
    expect(textOf(tester, 'report-trend-average-hint'), '按 30 天算');
    expect(textOf(tester, 'report-trend-total'), '234.50');
    expect(textOf(tester, 'report-trend-total-hint'), '共 7 笔');

    // 默认选中最近一个有支出的日子（25 日）。
    expect(textOf(tester, 'report-day-title'), '25日');
    expect(textOf(tester, 'report-day-total'), '12.00');
    expect(textOf(tester, 'report-day-row-0-merchant'), '早餐');
    expect(textOf(tester, 'report-day-row-0-amount'), '−12.00');
    expect(find.byKey(const Key('report-day-row-1')), findsNothing);
    expect(find.text('只列当天最大的 3 笔'), findsNothing);
  });

  testWidgets('tapping a day lists its three largest expenses', (tester) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出趋势'));

    // 22 日有 4 笔，只列最大的 3 笔，合计是 4 笔的总数。
    await tapTrendDay(tester, 22);
    expect(textOf(tester, 'report-day-title'), '22日');
    expect(textOf(tester, 'report-day-total'), '72.50');
    expect(
      [
        for (var i = 0; i < 3; i++)
          textOf(tester, 'report-day-row-$i-merchant'),
      ],
      ['火锅', '面馆', '打车'],
    );
    expect(textOf(tester, 'report-day-row-2-amount'), '−7.00');
    // 同一天的明细里不用再写几号。
    expect(textOf(tester, 'report-day-row-2-note'), '交通');
    expect(find.byKey(const Key('report-day-row-3')), findsNothing);
    expect(find.text('只列当天最大的 3 笔'), findsOneWidget);

    // 没有支出的日子照常显示，合计 0。
    await tapTrendDay(tester, 5);
    expect(textOf(tester, 'report-day-title'), '5日');
    expect(textOf(tester, 'report-day-total'), '0.00');
    expect(find.text('这天没有支出'), findsOneWidget);
    expect(find.byKey(const Key('report-day-row-0')), findsNothing);
  });

  testWidgets('the trend chart stops at today for the current month', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出趋势'));

    // 今天是 30 号：12 月有 31 天，只画到今天。
    expect(trendChart(tester).points.length, 30);
    expect(trendChart(tester).points.last.axisLabel, '30');

    // 历史月份画整月：11 月 30 天。
    await tester.tap(find.byKey(const Key('report-step-prev')));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('支出趋势'));
    expect(trendChart(tester).points.length, 30);
    expect(textOf(tester, 'report-trend-total'), '120.00');
    expect(textOf(tester, 'report-trend-total-hint'), '共 3 笔');
    expect(textOf(tester, 'report-trend-peak'), '50.00');
    expect(textOf(tester, 'report-trend-average'), '4.00');
    expect(trendChart(tester).selectedIndex, 17);
    await reveal(tester, find.text('支出趋势'));
    expect(textOf(tester, 'report-day-title'), '18日');
  });

  testWidgets('a day netted below zero by refunds is drawn at zero', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await add(
      repo,
      type: TransactionType.expense,
      amount: '10.00',
      category: 'food',
      merchant: '面馆',
      at: DateTime(2026, 12, 3, 12),
    );
    await add(
      repo,
      type: TransactionType.refund,
      amount: '70.00',
      category: 'food',
      merchant: '退款',
      at: DateTime(2026, 12, 3, 15),
    );
    await add(
      repo,
      type: TransactionType.expense,
      amount: '50.00',
      category: 'food',
      merchant: '火锅',
      at: DateTime(2026, 12, 5, 19),
    );
    await add(
      repo,
      type: TransactionType.expense,
      amount: '66.00',
      category: 'food',
      merchant: '火锅',
      at: DateTime(2026, 11, 18, 19),
    );
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出趋势'));

    // 3 日被退款冲成 −60.00，图上按 0 画；这个月的支出也被冲成负数，柱子同样按 0 画。
    expect(trendChart(tester).points[2].value, 0);
    expect(trendChart(tester).points[4].value, 5000);
    expect(textOf(tester, 'report-trend-total'), '-10.00');
    expect(expenseBars(tester).bars.last.value, 0);

    // 点这一天，金额照实显示。
    await tapTrendDay(tester, 3);
    expect(textOf(tester, 'report-day-total'), '-60.00');
    expect(textOf(tester, 'report-day-row-0-merchant'), '面馆');
  });

  testWidgets('tapping an expense under the trend chart opens the bill', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出趋势'));

    await tapTrendDay(tester, 22);
    await tester.tap(find.byKey(const Key('report-day-row-0')));
    await tester.pumpAndSettle();

    expect(find.byType(RecordPage), findsOneWidget);
    expect(find.text('45.00'), findsOneWidget);
    expect(find.text('火锅'), findsOneWidget);
  });

  testWidgets('monthly comparison charts six months and highlights this one', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('月支出对比'));

    final bars = expenseBars(tester);
    expect(bars.bars.map((bar) => bar.label), [
      '7月',
      '8月',
      '9月',
      '10月',
      '11月',
      '12月',
    ]);
    expect(bars.bars.map((bar) => bar.value), [0, 0, 0, 0, 12000, 23450]);
    // 本月高亮，默认看的是本月。
    expect(bars.highlightIndex, 5);
    expect(bars.selectedIndex, 5);
    expect(textOf(tester, 'report-compare-month'), '2026年12月');
    expect(textOf(tester, 'report-compare-amount'), '234.50');

    // 点别的月份看它的金额，点回本月恢复默认。
    await tapBar(tester, 4);
    expect(expenseBars(tester).selectedIndex, 4);
    expect(expenseBars(tester).highlightIndex, 5);
    expect(textOf(tester, 'report-compare-month'), '2026年11月');
    expect(textOf(tester, 'report-compare-amount'), '120.00');
    await tapBar(tester, 0);
    expect(textOf(tester, 'report-compare-month'), '2026年7月');
    expect(textOf(tester, 'report-compare-amount'), '0.00');
    await tapBar(tester, 5);
    expect(expenseBars(tester).selectedIndex, 5);
    expect(textOf(tester, 'report-compare-month'), '2026年12月');
    expect(textOf(tester, 'report-compare-amount'), '234.50');
  });

  testWidgets('the six months carry their years when they cross a year', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo, month: DateTime(2027, 1));

    expect(expenseBars(tester).bars.map((bar) => bar.label), [
      '2026年8月',
      '9月',
      '10月',
      '11月',
      '12月',
      '2027年1月',
    ]);
    expect(textOf(tester, 'report-compare-month'), '2027年1月');
  });

  testWidgets('category comparison says whether each top category went up', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('月支出对比'));

    expect(find.text('分类较上月'), findsOneWidget);
    // 只比本月支出最多的 3 个分类（日用 2.00 不在里面），从大到小。
    expect(
      [
        for (var i = 0; i < 3; i++) ...[
          textOf(tester, 'report-compare-category-$i-name'),
          textOf(tester, 'report-compare-category-$i-amount'),
          textOf(tester, 'report-compare-category-$i-change'),
        ],
      ],
      [
        '购物', '120.00', '上月无支出', //
        '餐饮', '75.50', '多了 45.50',
        '交通', '37.00', '少了 13.00',
      ],
    );
    expect(find.byKey(const Key('report-compare-category-3')), findsNothing);
    expect(find.byKey(const Key('report-compare-empty')), findsNothing);
  });

  testWidgets('a category that spent the same as last month is unchanged', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await add(
      repo,
      type: TransactionType.expense,
      amount: '30.00',
      category: 'food',
      merchant: '面馆',
      at: DateTime(2026, 12, 3, 12),
    );
    await add(
      repo,
      type: TransactionType.expense,
      amount: '30.00',
      category: 'food',
      merchant: '面馆',
      at: DateTime(2026, 11, 3, 12),
    );
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('月支出对比'));

    expect(textOf(tester, 'report-compare-category-0-name'), '餐饮');
    expect(textOf(tester, 'report-compare-category-0-amount'), '30.00');
    expect(textOf(tester, 'report-compare-category-0-change'), '持平');
  });

  testWidgets(
    'earlier months are still charted when this month has no expense',
    (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await add(
        repo,
        type: TransactionType.expense,
        amount: '66.00',
        category: 'food',
        merchant: '火锅',
        at: DateTime(2026, 11, 18, 19),
      );
      await pumpReport(tester, repo: repo);
      await reveal(tester, find.text('月支出对比'));

      expect(expenseBars(tester).bars.map((bar) => bar.value), [
        0,
        0,
        0,
        0,
        6600,
        0,
      ]);
      expect(textOf(tester, 'report-compare-amount'), '0.00');
      expect(textOf(tester, 'report-compare-empty'), '本月还没有支出，暂无对比');
      expect(find.byKey(const Key('report-compare-category-0')), findsNothing);
    },
  );

  testWidgets(
    'a month without expenses hides the trend and empties the comparison',
    (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await pumpReport(tester, repo: repo);

      // 一笔支出都没有：趋势图没什么可画，整块不显示；对比显示空态。
      expect(find.byKey(const Key('report-expense-trend')), findsNothing);
      expect(find.byType(TrendChart), findsNothing);
      expect(find.byType(BarChart), findsNothing);
      await reveal(tester, find.text('月支出对比'));
      expect(find.text('月支出对比'), findsOneWidget);
      expect(find.text('近六个月还没有支出'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('privacy mode masks the amounts on the trend and comparison', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.text('支出趋势'));

    await tester.tap(find.byKey(const Key('report-privacy-toggle')));
    await tester.pumpAndSettle();

    expect(textOf(tester, 'report-trend-peak'), '****');
    expect(textOf(tester, 'report-trend-average'), '****');
    expect(textOf(tester, 'report-trend-total'), '****');
    // 天数和笔数不是金额，照常显示。
    expect(textOf(tester, 'report-trend-average-hint'), '按 30 天算');
    expect(textOf(tester, 'report-trend-total-hint'), '共 7 笔');
    expect(textOf(tester, 'report-day-total'), '****');
    expect(textOf(tester, 'report-day-row-0-amount'), '−****');
    expect(trendChart(tester).hideAmounts, isTrue);
    expect(find.text('234.50'), findsNothing);
    expect(find.text('12.00'), findsNothing);

    await reveal(tester, find.text('月支出对比'));
    expect(textOf(tester, 'report-compare-amount'), '****');
    expect(expenseBars(tester).hideAmounts, isTrue);
    expect(textOf(tester, 'report-compare-category-0-amount'), '****');
    expect(textOf(tester, 'report-compare-category-1-change'), '多了 ****');
    expect(find.text('120.00'), findsNothing);
    expect(find.text('多了 45.50'), findsNothing);
  });

  testWidgets('the trend and comparison fit on a narrow screen', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(
      tester,
      repo: repo,
      size: const Size(320, 720),
      devicePixelRatio: 1,
    );

    await reveal(tester, find.text('支出趋势'));
    expect(trendChart(tester).points.length, 30);
    await tapTrendDay(tester, 22);
    expect(textOf(tester, 'report-day-total'), '72.50');
    await reveal(tester, find.text('月支出对比'));
    await tapBar(tester, 4);
    expect(textOf(tester, 'report-compare-amount'), '120.00');
    expect(find.text('多了 45.50'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  /// 收入来自两个分类的几个月，用来测收入板块。
  ///
  /// 12 月收入 10000.00：工资 8000.00、其他收入 2000.00（1500.00 + 500.00）。
  /// 11 月收入 6000.00，10 月收入 5000.00，都是工资。
  Future<InMemoryLedgerRepository> seedIncomeRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    Future<void> income(
      String amount,
      String category,
      String merchant,
      DateTime at,
    ) => add(
      repo,
      type: TransactionType.income,
      amount: amount,
      category: category,
      merchant: merchant,
      at: at,
    );

    await income('8000.00', 'salary', '工资', DateTime(2026, 12, 5, 9));
    await income(
      '1500.00',
      'income_other',
      '闲鱼卖闲置',
      DateTime(2026, 12, 12, 20),
    );
    await income('500.00', 'income_other', '红包', DateTime(2026, 12, 20, 12));
    await income('6000.00', 'salary', '工资', DateTime(2026, 11, 5, 9));
    await income('5000.00', 'salary', '工资', DateTime(2026, 10, 10, 9));
    return repo;
  }

  Rect incomeBarsRect(WidgetTester tester) =>
      tester.getRect(find.byKey(const Key('report-income-compare-bars')));

  BarChart incomeBars(WidgetTester tester) => tester.widget<BarChart>(
    find.byKey(const Key('report-income-compare-bars')),
  );

  /// 点月收入对比里第 [index] 根柱。
  Future<void> tapIncomeBar(WidgetTester tester, int index) async {
    final rect = incomeBarsRect(tester);
    await tester.tapAt(
      rect.topLeft +
          BarChartPainter.barCenter(
            index,
            incomeBars(tester).bars.length,
            rect.size,
          ),
    );
    await tester.pumpAndSettle();
  }

  /// 第 [index] 个收入分类的进度条画到了多长（0 到 1）。
  double? incomeBarValue(WidgetTester tester, int index) => tester
      .widget<LinearProgressIndicator>(
        find.byKey(Key('report-income-category-$index-bar')),
      )
      .value;

  testWidgets('income shows the total and each source with its share and bar', (
    tester,
  ) async {
    final repo = await seedIncomeRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.byKey(const Key('report-income')));

    expect(textOf(tester, 'report-income-total'), '10000.00');
    // 分类从大到小，每行是类别名、占比、金额。
    expect(textOf(tester, 'report-income-category-0-name'), '工资');
    expect(textOf(tester, 'report-income-category-0-share'), '80.0%');
    expect(textOf(tester, 'report-income-category-0-amount'), '8000.00');
    expect(textOf(tester, 'report-income-category-1-name'), '其他收入');
    expect(textOf(tester, 'report-income-category-1-share'), '20.0%');
    expect(textOf(tester, 'report-income-category-1-amount'), '2000.00');
    expect(find.byKey(const Key('report-income-category-2')), findsNothing);
    // 进度条的长度就是占比。
    expect(incomeBarValue(tester, 0), closeTo(0.8, 0.001));
    expect(incomeBarValue(tester, 1), closeTo(0.2, 0.001));
  });

  testWidgets(
    'the income comparison charts six months and highlights this one',
    (tester) async {
      final repo = await seedIncomeRepo();
      await pumpReport(tester, repo: repo);
      await reveal(tester, find.byKey(const Key('report-income-compare-bars')));

      expect(find.text('月收入对比'), findsOneWidget);
      final chart = incomeBars(tester);
      expect(chart.bars.map((bar) => bar.label), [
        '7月',
        '8月',
        '9月',
        '10月',
        '11月',
        '12月',
      ]);
      expect(chart.bars.map((bar) => bar.value), [
        0,
        0,
        0,
        500000,
        600000,
        1000000,
      ]);
      expect(chart.highlightIndex, 5);
      expect(textOf(tester, 'report-income-compare-month'), '2026年12月');
      expect(textOf(tester, 'report-income-compare-amount'), '10000.00');

      // 点别的月份，上面一行换成那个月的收入。
      await tapIncomeBar(tester, 4);
      expect(textOf(tester, 'report-income-compare-month'), '2026年11月');
      expect(textOf(tester, 'report-income-compare-amount'), '6000.00');
      await tapIncomeBar(tester, 5);
      expect(textOf(tester, 'report-income-compare-month'), '2026年12月');
    },
  );

  testWidgets(
    'a month without income shows an empty state and keeps the comparison',
    (tester) async {
      // 只有 10 月有收入：看 12 月时本月没有收入，近六个月的对比还在。
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await add(
        repo,
        type: TransactionType.income,
        amount: '5000.00',
        category: 'salary',
        merchant: '工资',
        at: DateTime(2026, 10, 10, 9),
      );
      await pumpReport(tester, repo: repo);
      await reveal(tester, find.byKey(const Key('report-income')));

      expect(textOf(tester, 'report-income-total'), '0.00');
      expect(find.text('本月还没有收入'), findsOneWidget);
      expect(find.byKey(const Key('report-income-category-0')), findsNothing);
      expect(incomeBars(tester).bars.map((bar) => bar.value), [
        0,
        0,
        0,
        500000,
        0,
        0,
      ]);
      expect(textOf(tester, 'report-income-compare-amount'), '0.00');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a ledger without any income leaves the comparison out', (
    tester,
  ) async {
    final repo = await seedTrendRepo();
    await pumpReport(tester, repo: repo);
    await reveal(tester, find.byKey(const Key('report-income')));

    expect(textOf(tester, 'report-income-total'), '0.00');
    expect(find.text('本月还没有收入'), findsOneWidget);
    expect(find.text('月收入对比'), findsNothing);
    expect(find.byKey(const Key('report-income-compare-bars')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('privacy mode masks the amounts on the income card', (
    tester,
  ) async {
    final repo = await seedIncomeRepo();
    await pumpReport(tester, repo: repo);
    await tester.tap(find.byKey(const Key('report-privacy-toggle')));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const Key('report-income')));

    expect(textOf(tester, 'report-income-total'), '****');
    expect(textOf(tester, 'report-income-category-0-amount'), '****');
    // 占比不是金额，照常显示。
    expect(textOf(tester, 'report-income-category-0-share'), '80.0%');
    expect(incomeBarValue(tester, 0), closeTo(0.8, 0.001));
    expect(incomeBars(tester).hideAmounts, isTrue);
    expect(textOf(tester, 'report-income-compare-amount'), '****');
    expect(find.text('10000.00'), findsNothing);
    expect(find.text('8000.00'), findsNothing);
  });

  testWidgets('the income card fits on a narrow screen', (tester) async {
    final repo = await seedIncomeRepo();
    await pumpReport(
      tester,
      repo: repo,
      size: const Size(320, 720),
      devicePixelRatio: 1,
    );

    await reveal(tester, find.byKey(const Key('report-income')));
    expect(textOf(tester, 'report-income-category-0-share'), '80.0%');
    expect(textOf(tester, 'report-income-category-0-amount'), '8000.00');
    await reveal(tester, find.byKey(const Key('report-income-compare-bars')));
    await tapIncomeBar(tester, 3);
    expect(textOf(tester, 'report-income-compare-amount'), '5000.00');
    expect(tester.takeException(), isNull);
  });
}
