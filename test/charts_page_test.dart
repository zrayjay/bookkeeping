import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/glass_segmented_tabs.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 点折线图上第 [index] 个数据点的位置，选中它。
///
/// 折线图是自绘的，数据点的位置只有绘制时才知道，所以这里按同样的算法
/// 算出坐标：绘图区左右各留一点边距，数据点在绘图区里均匀排开。
Future<void> _tapChartPoint(WidgetTester tester, int index) async {
  final chart = find.byKey(const Key('charts-trend-chart'));
  final rect = tester.getRect(chart);
  // 与 _YouthLinePainter 里的边距保持一致。
  const left = 42.0;
  const right = 8.0;
  final plotWidth = rect.width - left - right;
  final dx = rect.left + left + plotWidth * index / 11;
  await tester.tapAt(Offset(dx, rect.top + 60));
}

/// 折线图卡片里选中某一天（月）的横幅：日期、几笔、金额是并排的三个文字。
/// 同一个金额还会出现在合计和分类占比里，所以只在横幅里面找。
void expectSelectedBanner(String label, int count, String amount) {
  final banner = find.byKey(const Key('charts-selected-banner'));
  expect(banner, findsOneWidget);
  for (final text in [label, '$count 笔', amount]) {
    expect(
      find.descendant(of: banner, matching: find.text(text)),
      findsOneWidget,
    );
  }
}

void main() {
  /// 折线图下方的明细列表：每一行的 key 都是 charts-detail-<序号>。
  Finder detailRows() => find.byWidgetPredicate(
    (widget) =>
        widget.key is ValueKey<String> &&
        (widget.key as ValueKey<String>).value.startsWith('charts-detail-'),
  );

  testWidgets('analysis chart shows axis amounts without a detail list', (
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
    // 明细列表整块去掉：标题和一行行的明细都不再有，高度留给图表和分类占比。
    expect(detailRows(), findsNothing);
    expect(find.text('每月明细'), findsNothing);
    expect(find.text('有记账的日期'), findsNothing);
    expect(find.text('每日明细'), findsNothing);
    expect(find.textContaining('点选图表'), findsNothing);
    expect(find.text('看清这段时间钱花在哪'), findsNothing);
    // 各月金额还可以在折线图卡片的选中横幅里看：默认选中最后一个有数据的月（12 月）。
    expect(find.text('12月'), findsWidgets);
    expect(find.text('11月'), findsNothing);
    expect(find.text('22.50'), findsOneWidget);
    expect(find.text('6.00'), findsNothing);
    expectSelectedBanner('12月', 2, '22.50');

    // 点图表上 11 月的位置，横幅换成 11 月那一笔。
    await _tapChartPoint(tester, 10);
    await tester.pumpAndSettle();
    expectSelectedBanner('11月', 1, '6.00');
    expect(find.text('12月'), findsNothing);

    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(find.textContaining('日均'), findsOneWidget);
    // 默认选中 12 月最后一个有数据的日子（12/22）。
    expectSelectedBanner('12/22', 1, '18.50');
    expect(detailRows(), findsNothing);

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

    expect(find.byKey(const Key('charts-period-switcher')), findsOneWidget);
    expect(find.byKey(const Key('charts-category-filter')), findsOneWidget);
    expect(find.byKey(const Key('charts-account-filter')), findsOneWidget);
    expect(find.byKey(const Key('charts-filter-clear')), findsNothing);

    expect(detailRows(), findsNothing);

    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(detailRows(), findsNothing);
    // 12 月两笔合计 22.50；默认选中有数据的最后一天（12/22），横幅里是那一天的一笔。
    expect(find.text('22.50'), findsWidgets);
    expectSelectedBanner('12/22', 1, '18.50');

    await tester.tap(find.byKey(const Key('charts-category-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交通').last);
    await tester.pumpAndSettle();
    expect(find.text('这段时间支出'), findsOneWidget);
    // 合计只剩地铁那一笔；横幅默认落到唯一有数据的 12/21。
    expect(find.text('4.00'), findsWidgets);
    expectSelectedBanner('12/21', 1, '4.00');
    expect(find.text('18.50'), findsNothing);
    expect(find.text('地铁'), findsNothing);
    // 用到筛选后，「清除筛选」才出现。
    expect(find.byKey(const Key('charts-filter-clear')), findsOneWidget);

    await tester.tap(find.byKey(const Key('charts-filter-clear')));
    await tester.pumpAndSettle();
    expect(find.text('22.50'), findsWidgets);
    expectSelectedBanner('12/22', 1, '18.50');
    expect(find.byKey(const Key('charts-filter-clear')), findsNothing);

    // 只留下微信支付的地铁那一笔：合计 4.00，分类占比里只剩交通。
    await tester.tap(find.byKey(const Key('charts-account-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('微信').last);
    await tester.pumpAndSettle();
    expectSelectedBanner('12/21', 1, '4.00');
    await tester.scrollUntilVisible(find.text('分类占比'), 300);
    await tester.pumpAndSettle();
    expect(find.text('交通'), findsWidgets);
    expect(find.text('餐饮'), findsNothing);

    await tester.tap(find.byKey(const Key('charts-filter-clear')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('charts-period-switcher')),
      -300,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('charts-period-switcher')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListWheelScrollView).last,
      const Offset(0, 42),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('6.00'), findsWidgets);
    expect(find.text('22.50'), findsNothing);
    // 11 月只有一笔，横幅默认选中 11/3 那天。
    expectSelectedBanner('11/3', 1, '6.00');
  });

  testWidgets('period switcher follows week month and year range', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    // 2026-12-23 是周三，属于第 52 周（12/21–12/27）；12/22 也在第 52 周。
    final clock = FixedClock(DateTime(2026, 12, 23, 9));
    for (final entry in [
      // 2026 年第 52 周。
      ('18.50', DateTime(2026, 12, 22, 12)),
      // 2026 年第 2 周（1/5 是周一）。
      ('6.00', DateTime(2026, 1, 6, 8)),
      // 2024 年第 1 周（2024-01-01 周一）。
      ('9.00', DateTime(2024, 1, 2, 8)),
      // 1999 年第 26 周（周一 1999-06-28）：第一笔账，比任何写死的年份下限都早。
      ('4.00', DateTime(1999, 7, 1, 8)),
    ]) {
      await AddManualEntry(repo, clock).call(
        AddManualEntryCommand(
          type: TransactionType.expense,
          amountYuan: entry.$1,
          accountId: 'cash',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          occurredAt: entry.$2,
        ),
      );
    }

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
          clockProvider.overrideWithValue(clock),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    String periodLabel() => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('charts-period-switcher')),
            matching: find.byType(Text),
          ),
        )
        .data!;

    bool stepEnabled(String key) => tester
        .widget<IconButton>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed !=
        null;

    expect(periodLabel(), '2026年');
    expect(find.text('2026年12月'), findsNothing);
    // 年范围：今年不能再往后，但可以往前翻到有账的年份。
    expect(stepEnabled('charts-period-next'), isFalse);
    expect(stepEnabled('charts-period-prev'), isTrue);
    // 置灰的箭头要一眼看得出不能点：比可点的箭头淡很多。
    // 按钮把颜色放在 IconTheme 上，Icon 自己不带颜色。按钮里有多层
    // IconTheme，最靠近图标的那一层才是它实际用的颜色。
    Color arrowColor(String key) {
      final icon = find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(Icon),
      );
      final themes = find.ancestor(of: icon, matching: find.byType(IconTheme));
      return tester.widget<IconTheme>(themes.first).data.color!;
    }
    final enabledArrow = arrowColor('charts-period-prev');
    final disabledArrow = arrowColor('charts-period-next');
    // 可点的箭头是正文色（深），置灰的是很浅的灰。
    expect(enabledArrow, AppTheme.ink);
    expect(disabledArrow, AppTheme.line);
    expect(disabledArrow.computeLuminance(), greaterThan(0.8));
    expect(enabledArrow.computeLuminance(), lessThan(0.1));

    // 年范围往前的第一站是 2024（2025 没有账，直接跳过），再往前是 1999。
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '2024年');
    expect(find.text('9.00'), findsWidgets);
    expect(find.text('18.50'), findsNothing);
    expect(detailRows(), findsNothing);
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '1999年');
    expect(find.text('4.00'), findsWidgets);
    // 1999 是第一笔账所在的年份，不能再往前。
    expect(stepEnabled('charts-period-prev'), isFalse);
    expect(stepEnabled('charts-period-next'), isTrue);
    await tester.tap(find.byKey(const Key('charts-period-next')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '2024年');

    // 年份列表只有有账的年份和今年，没有数据的 2025、2023…2000 都不出现。
    await tester.tap(find.byKey(const Key('charts-period-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('选择年份'), findsOneWidget);
    for (final year in ['2026', '2024', '1999']) {
      expect(find.text(year), findsWidgets);
    }
    for (final year in ['2025', '2023', '2000', '1998']) {
      expect(find.text(year), findsNothing);
    }
    await tester.tap(find.text('2026').last);
    await tester.pumpAndSettle();
    expect(periodLabel(), '2026年');

    // 月范围同样能左右切，按月走。
    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(periodLabel(), '2026年12月');
    expect(stepEnabled('charts-period-next'), isFalse);
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '2026年11月');
    expect(stepEnabled('charts-period-next'), isTrue);

    // 周范围：默认近 7 天，按 ‹ 回到上一周（ ISO 的第 51 周），再往前是第 50 周。
    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(periodLabel(), '近7天');
    expect(stepEnabled('charts-period-next'), isFalse);
    expect(stepEnabled('charts-period-prev'), isTrue);
    // 近 7 天只有 12/22 那一笔，横幅默认选中那一天。
    expectSelectedBanner('12/22', 1, '18.50');
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '2026年 第51周');
    // 12/22 属于第 52 周，所以第 51 周没有账：合计是 0。
    expect(find.text('0.00'), findsWidgets);
    expect(find.text('18.50'), findsNothing);
    expect(detailRows(), findsNothing);
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '2026年 第50周');
    expect(stepEnabled('charts-period-next'), isTrue);

    // 周选择器：按年分组，只列有账的年份；选中年份后是那一年的周网格。
    await tester.tap(find.byKey(const Key('charts-period-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('选择周'), findsOneWidget);
    // 弹层停在选中的周（2026 年第 50 周）所在的年份。
    expect(find.text('2026年'), findsOneWidget);
    expect(find.text('2024年'), findsNothing);
    expect(find.text('1999年'), findsNothing);
    // 顶部标签显示的是选中的第 50 周，所以「近7天」只在弹层里出现一次。
    expect(find.text('近7天'), findsOneWidget);
    // 本周之后的第 53 周不出现。
    expect(find.byKey(const ValueKey<String>('week-2026-53')), findsNothing);

    // 年份一行用左右箭头切换，只停在有账的年份上：2026 的上一个是 2024，
    // 再上一个是 1999（2025、2023…2000 没有账，直接跳过）。
    Finder yearArrow(String key) => find.byKey(ValueKey<String>(key));
    expect(
      tester.widget<IconButton>(yearArrow('week-year-next')).onPressed,
      isNull,
    );
    await tester.tap(yearArrow('week-year-prev'));
    await tester.pumpAndSettle();
    expect(find.text('2024年'), findsOneWidget);
    expect(find.text('2026年'), findsNothing);
    await tester.tap(yearArrow('week-year-prev'));
    await tester.pumpAndSettle();
    expect(find.text('1999年'), findsOneWidget);
    // 1999 是第一笔账所在的年份，不能再往前。
    expect(
      tester.widget<IconButton>(yearArrow('week-year-prev')).onPressed,
      isNull,
    );

    // 1999 年只从第一笔账所在的第 26 周开始：打开时停在最后一周（第 52 周），
    // 往上滚到底，第 25 周不出现，第 26 周带着日期范围。
    await tester.drag(
      find.byKey(const ValueKey<String>('week-grid')),
      const Offset(0, 20000),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('week-1999-25')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('week-1999-26')),
        matching: find.text('6/28–7/4'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey<String>('week-1999-26')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '1999年 第26周');
    expect(find.text('4.00'), findsWidgets);
    expect(find.text('18.50'), findsNothing);
    // 第 26 周只有 7/1 那一笔，横幅默认选中它。
    expectSelectedBanner('7/1', 1, '4.00');
    // 已经是第一笔账所在的那一周，不能再往前；可以往后走。
    expect(stepEnabled('charts-period-prev'), isFalse);
    expect(stepEnabled('charts-period-next'), isTrue);
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '1999年 第26周');
    await tester.tap(find.byKey(const Key('charts-period-next')));
    await tester.pumpAndSettle();
    expect(periodLabel(), '1999年 第27周');
    expect(find.text('4.00'), findsNothing);
    expect(detailRows(), findsNothing);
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
    expect(detailRows(), findsNothing);
    // 月范围：只算 12 月，支出合计 18.50；11 月那笔不算。
    expect(find.text('18.50'), findsWidgets);
    expect(find.text('24.50'), findsNothing);
    expect(find.text('6.00'), findsNothing);
    // 默认选中 12/22 那天，横幅里是它的金额。
    expectSelectedBanner('12/22', 1, '18.50');
    expect(find.text('11/3'), findsNothing);

    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(find.text('这段时间收入'), findsOneWidget);
    expect(detailRows(), findsNothing);
    expectSelectedBanner('12/20', 1, '20.00');
    // 支出不算进来。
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

  testWidgets('detail list is gone and category share follows the chart', (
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
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          clockProvider.overrideWithValue(clock),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    // 周、月、年三个范围都不再有折线图下方的明细列表：没有明细行，也没有标题。
    // 图表卡片里的选中横幅是唯一显示笔数的地方，所以「1 笔」只出现一次。
    for (final range in ['周', '月', '年']) {
      await tester.tap(find.text(range));
      await tester.pumpAndSettle();

      expect(detailRows(), findsNothing);
      for (final title in ['每日明细', '有记账的日期', '每月明细']) {
        expect(find.text(title), findsNothing);
      }
      // 没有数据的日子也不会以「0 笔」的形式列出来。
      expect(find.textContaining('笔'), findsOneWidget);
      expect(find.text('0.00'), findsNothing);

      // 图表卡片下面紧跟着就是「分类占比」，中间不再隔着一长串明细。
      final card = tester.getRect(find.byKey(const Key('charts-summary-card')));
      final share = tester.getRect(find.text('分类占比'));
      expect(share.top - card.bottom, lessThan(48));
    }
  });

  testWidgets('compact header leaves most of the screen to the chart', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();

    // 和 Pixel 系列一致的视口：360x800 逻辑像素。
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
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    expect(find.text('看清这段时间钱花在哪'), findsNothing);
    expect(find.byType(GlassSegmentedTabs), findsNWidgets(2));

    final typeTabs = tester.getRect(find.byType(GlassSegmentedTabs).first);
    final rangeTabs = tester.getRect(find.byType(GlassSegmentedTabs).last);
    // 支出/收入 和 周/月/年 并成一行，不再各占一行。
    expect(typeTabs.top, rangeTabs.top);
    expect(typeTabs.right, lessThanOrEqualTo(rangeTabs.left));

    final tabTop = tester.getRect(find.text('分析').last).top;
    final chartCard = tester.getRect(find.byKey(const Key('charts-summary-card')));
    final period = tester.getRect(
      find.byKey(const Key('charts-period-switcher')),
    );
    // 头部只占标题、分段、周期三行：内容在 Tab 栏上方两倍多的空间里开始。
    expect(chartCard.top, lessThan(tabTop - 280));
    expect(chartCard.top, greaterThan(period.bottom));
    // 头部收起后，首屏能露出至少 260 逻辑像素的图表内容。
    expect(tabTop - chartCard.top, greaterThan(260));
  });

  // iPhone 15 (393x852) 和更窄的 320 宽屏幕：紧凑头部不换行、不溢出。
  for (final (width, height, ratio) in [
    (1179.0, 2556.0, 3.0),
    (320.0, 640.0, 1.0),
  ]) {
    testWidgets('compact header fits a ${width.toInt()}pt wide phone', (
      tester,
    ) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      final clock = FixedClock(DateTime(2026, 12, 30, 9));
      await AddManualEntry(repo, clock).call(
        AddManualEntryCommand(
          type: TransactionType.expense,
          amountYuan: '18.50',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          occurredAt: DateTime(2026, 12, 28, 12),
        ),
      );

      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = ratio;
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
            clockProvider.overrideWithValue(clock),
          ],
          child: const BookkeepingApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('分析'));
      await tester.pumpAndSettle();

      final logicalWidth = width / ratio;
      final header = find.byKey(const Key('charts-period-switcher'));
      // 两个分段控件和周期行都留在屏幕内，周期行没有被挤出成多行。
      for (final element in find.byType(GlassSegmentedTabs).evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(logicalWidth));
        expect(rect.height, 38);
      }
      expect(tester.getRect(header).bottom, lessThanOrEqualTo(220));
      expect(tester.getRect(find.byKey(const Key('charts-account-filter'))).right,
          lessThanOrEqualTo(logicalWidth));

      // 最长的周期标签（2026年 第53周）加两个筛选按钮也放得下。
      await tester.tap(find.text('周'));
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('第53周'));
      await tester.pumpAndSettle();
      expect(tester.getRect(header).right, lessThanOrEqualTo(
        tester.getRect(find.byKey(const Key('charts-period-next'))).left,
      ));
      expect(find.text('12/28'), findsWidgets);
      expect(detailRows(), findsNothing);

      await tester.tap(find.byKey(const Key('charts-category-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('餐饮').last);
      await tester.pumpAndSettle();
      final clear = tester.getRect(find.byKey(const Key('charts-filter-clear')));
      expect(clear.right, lessThanOrEqualTo(logicalWidth));
      expect(clear.left, greaterThanOrEqualTo(
        tester.getRect(find.byKey(const Key('charts-account-filter'))).right,
      ));
    });
  }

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

  testWidgets('opening analysis from home drops the week picked last time', (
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
    // 往前翻周最多翻到第一笔账所在的周，所以再记一笔更早的。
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
          clockProvider.overrideWithValue(clock),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    String periodLabel() => tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('charts-period-switcher')),
        matching: find.byType(Text),
      ),
    ).data!;

    // 先在周范围里往前翻两周，选中一个具体的周。
    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('charts-period-prev')));
    await tester.pumpAndSettle();
    final remembered = periodLabel();
    expect(remembered, isNot('近7天'));
    expect(remembered, '2026年 第50周');

    // 从首页的「支出」进来：分析页看的是首页当前的月份（12 月）。
    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('支出'));
    await tester.pumpAndSettle();
    expect(find.text('2026年12月'), findsOneWidget);

    // 再切到周：是「近 7 天」，不是上次选过的第 50 周。
    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(periodLabel(), '近7天');
  });

  // 时钟往回拨之后，账本里可能留下「今天以后」的账。它们还没有发生：分析页
  // 的年、月范围和首页的本月合计都不算它们，三处的数字对得上。
  testWidgets('future-dated bills are left out of analysis and home totals', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 9));
    Future<void> put(String id, DateTime at, String yuan) =>
        repo.saveTransaction(
          LedgerTransaction(
            id: id,
            type: TransactionType.expense,
            amount: Money.parseYuan(yuan).requireValue,
            occurredAt: at,
            accountId: 'cash',
            categoryId: 'food',
            merchant: '测试',
            note: '',
            source: EntrySource.manual,
            fingerprint: id,
            createdAt: at,
            updatedAt: at,
          ),
        );
    await put('past', DateTime(2026, 11, 10), '10.00');
    await put('this-month', DateTime(2026, 12, 20), '20.00');
    await put('later-today', DateTime(2026, 12, 23, 18), '4.00');
    await put('future', DateTime(2026, 12, 30), '40.00');
    await put('next-year', DateTime(2027, 1, 5), '80.00');

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          clockProvider.overrideWithValue(clock),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    /// 一张卡片里的全部文字。
    /// 一张卡片里的全部文字。
    List<String?> textsOf(Key card) => tester.widgetList<Text>(
      find.descendant(of: find.byKey(card), matching: find.byType(Text)),
    ).map((text) => text.data).toList();

    // 分析页合计卡里，标题「这段时间支出」下面那个数。
    String analysisTotal() =>
        textsOf(const Key('charts-summary-card'))[1]!;

    // 首页本月支出：12 月已经发生的 20.00 + 4.00。还没发生的 40.00 不算；
    // 上个月的 10.00 和明年的 80.00 本来就不在本月。
    expect(textsOf(const Key('home-summary-card')), contains('24.00'));
    expect(textsOf(const Key('home-summary-card')), isNot(contains('64.00')));

    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();

    // 年范围（默认）：2026 年只算到今天，11 月的 10.00 也在里面。
    expect(analysisTotal(), '34.00');
    expect(find.text('2027'), findsNothing);
    // 月范围：12 月，和首页的本月支出是同一个数。
    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(analysisTotal(), '24.00');
    // 周范围：近 7 天（12/17 到 12/23）。
    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(analysisTotal(), '24.00');
  });
}
