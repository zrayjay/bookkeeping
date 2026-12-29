import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/features/home/home_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void _noop() {}

void main() {
  Future<InMemoryLedgerRepository> seededRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final now = DateTime.now();
    await AddManualEntry(repo, FixedClock(now)).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12.50',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '测试商户',
        note: '',
        occurredAt: DateTime(now.year, now.month, now.day, 12),
      ),
    );
    return repo;
  }

  Future<void> pumpHome(
    WidgetTester tester,
    InMemoryLedgerRepository repo, {
    int pendingCount = 0,
    VoidCallback onOpenInbox = _noop,
    bool modelReady = false,
    Size physicalSize = const Size(1080, 2400),
  }) async {
    tester.view.physicalSize = physicalSize;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(
              modelReady
                  ? const ModelSettings(
                      enabled: true,
                      baseUrl: 'https://example.com/v1',
                      apiKey: 'test-key',
                      model: 'demo-model',
                    )
                  : const ModelSettings.disabled(),
            ),
          ),
          assistantProfileStoreProvider.overrideWithValue(
            InMemoryAssistantProfileStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          chatHistoryStoreProvider.overrideWithValue(
            InMemoryChatHistoryStore(),
          ),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: HomePage(
              pendingCount: pendingCount,
              onOpenInbox: onOpenInbox,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('swipes a bill left to reveal delete and can cancel', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    expect(find.text('测试商户'), findsOneWidget);
    expect(find.text('删除'), findsNothing);

    await tester.drag(find.text('测试商户'), const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除这笔账？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('测试商户'), findsOneWidget);
    expect(await repo.listTransactions(), hasLength(1));
  });

  testWidgets('confirming swipe delete removes the bill', (tester) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    await tester.drag(find.text('测试商户'), const Offset(-240, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();

    expect(find.text('测试商户'), findsNothing);
    expect(await repo.listTransactions(), isEmpty);
  });

  testWidgets('long-pressing a bill does not open a modify or delete sheet', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    await tester.longPress(find.text('测试商户'));
    await tester.pumpAndSettle();
    expect(find.text('修改'), findsNothing);
    expect(find.text('删除这笔账？'), findsNothing);
    if (find.text('保存修改').evaluate().isNotEmpty) {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('测试商户'));
    await tester.pumpAndSettle();
    expect(find.text('保存修改'), findsOneWidget);
  });

  testWidgets(
    'pending hint uses icon and stays clear of the assistant button',
    (tester) async {
      final repo = await seededRepo();
      var opened = 0;
      await pumpHome(
        tester,
        repo,
        pendingCount: 1,
        modelReady: true,
        onOpenInbox: () => opened += 1,
        physicalSize: const Size(1080, 2400),
      );

      expect(tester.takeException(), isNull);
      expect(find.textContaining('待确认'), findsNothing);
      expect(find.byTooltip('小账'), findsOneWidget);
      expect(find.byTooltip('有 1 笔需要确认'), findsOneWidget);
      expect(find.text('1'), findsWidgets);

      final pendingButton = find.byTooltip('有 1 笔需要确认');
      final pendingIcon = tester.widget<Icon>(
        find.descendant(
          of: pendingButton,
          matching: find.byIcon(Icons.pending_actions_rounded),
        ),
      );
      final pendingBadge = tester.widget<Badge>(
        find.descendant(of: pendingButton, matching: find.byType(Badge)),
      );
      expect(pendingIcon.color, AppTheme.primary);
      expect(pendingBadge.backgroundColor, AppTheme.expense);
      expect(pendingIcon.color, isNot(pendingBadge.backgroundColor));

      final pending = tester.getRect(pendingButton);
      final assistant = tester.getRect(find.byTooltip('小账'));
      expect(pending.right, lessThanOrEqualTo(assistant.left));
      expect(assistant.right, lessThanOrEqualTo(360));

      await tester.tap(find.byTooltip('有 1 笔需要确认'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    },
  );

  testWidgets('pulling down at the top shows next month after release', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
    );
    container.read(selectedMonthProvider.notifier).setMonth(previous);
    await tester.pumpAndSettle();
    expect(find.text('${previous.year}年${previous.month}月'), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await gesture.moveBy(const Offset(0, 48));
    await tester.pump();
    expect(find.text('下拉查看下个月'), findsOneWidget);

    await gesture.moveBy(const Offset(0, 80));
    await tester.pump();
    expect(find.text('松开可查看下个月'), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('${now.year}年${now.month}月'), findsOneWidget);
    expect(find.text('测试商户'), findsOneWidget);
  });

  testWidgets('pulling past the bottom opens last month', (tester) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await gesture.moveBy(const Offset(0, -48));
    await tester.pump();
    expect(find.text('上拉查看上个月'), findsOneWidget);

    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(find.text('松开可查看上个月'), findsOneWidget);

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('测试商户'), findsOneWidget);
    expect(find.text('这个月还没有账'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('这个月还没有账')).dy,
      greaterThan(tester.getTopLeft(find.text('测试商户')).dy),
    );

    await tester.pumpAndSettle();
    expect(find.text('${previous.year}年${previous.month}月'), findsOneWidget);
    expect(find.text('这个月还没有账'), findsOneWidget);
    expect(find.text('测试商户'), findsNothing);
  });

  testWidgets(
    'releasing a top pull animates the list back instead of snapping',
    (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);
      final now = DateTime.now();
      final previous = DateTime(now.year, now.month - 1);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
      );
      container.read(selectedMonthProvider.notifier).setMonth(previous);
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      await gesture.moveBy(const Offset(0, 48));
      await tester.pump();
      expect(find.text('下拉查看下个月'), findsOneWidget);

      await gesture.up();
      await tester.pump();
      expect(find.text('下拉查看下个月'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('下拉查看下个月'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('下拉查看下个月'), findsNothing);
      expect(find.text('${previous.year}年${previous.month}月'), findsOneWidget);
    },
  );

  testWidgets(
    'releasing a bottom pull animates the list back instead of snapping',
    (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      await gesture.moveBy(const Offset(0, -48));
      await tester.pump();
      expect(find.text('上拉查看上个月'), findsOneWidget);

      await gesture.up();
      await tester.pump();
      expect(find.text('上拉查看上个月'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('上拉查看上个月'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('上拉查看上个月'), findsNothing);
      expect(find.text('测试商户'), findsOneWidget);
    },
  );

  testWidgets('top month pull hint sits in the revealed gap above the list', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
    );
    container.read(selectedMonthProvider.notifier).setMonth(previous);
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await gesture.moveBy(const Offset(0, 48));
    await tester.pump();

    final hint = tester.getRect(find.text('下拉查看下个月'));
    final summary = tester.getRect(find.text('本月结余'));
    expect(hint.bottom, lessThanOrEqualTo(summary.top));
    expect(find.text('继续下拉查看上个月'), findsNothing);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'bottom month pull hint sits in the revealed gap below the list',
    (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      await gesture.moveBy(const Offset(0, -48));
      await tester.pump();

      final hint = tester.getRect(find.text('上拉查看上个月'));
      final bill = tester.getRect(find.text('测试商户'));
      final footer = tester.getRect(find.text('没有更多了'));
      expect(hint.top, greaterThanOrEqualTo(bill.bottom));
      expect(hint.top, greaterThanOrEqualTo(footer.bottom));
      expect(find.text('继续下拉查看上个月'), findsNothing);

      await gesture.up();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('returning to the start after a top pull does not change month', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
    );
    container.read(selectedMonthProvider.notifier).setMonth(previous);
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await gesture.moveBy(const Offset(0, 128));
    await tester.pump();
    expect(find.text('松开可查看下个月'), findsOneWidget);

    await gesture.moveBy(const Offset(0, -128));
    await tester.pump();
    expect(find.text('松开可查看下个月'), findsNothing);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('${previous.year}年${previous.month}月'), findsOneWidget);
    expect(find.text('${now.year}年${now.month}月'), findsNothing);
  });

  testWidgets(
    'returning to the start after a bottom pull does not change month',
    (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);
      final now = DateTime.now();
      final previous = DateTime(now.year, now.month - 1);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      await gesture.moveBy(const Offset(0, -128));
      await tester.pump();
      expect(find.text('松开可查看上个月'), findsOneWidget);

      await gesture.moveBy(const Offset(0, 128));
      await tester.pump();
      expect(find.text('松开可查看上个月'), findsNothing);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('${now.year}年${now.month}月'), findsOneWidget);
      expect(find.text('${previous.year}年${previous.month}月'), findsNothing);
    },
  );

  testWidgets(
    'month pull stops at the earliest month and never opens a future month',
    (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);
      final now = DateTime.now();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
      );

      expect(find.text('${now.year}年${now.month}月'), findsOneWidget);
      final futureGesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      await futureGesture.moveBy(const Offset(0, 120));
      await tester.pump();
      expect(find.text('已经是最新月份'), findsOneWidget);
      await futureGesture.up();
      await tester.pumpAndSettle();
      expect(find.text('${now.year}年${now.month}月'), findsOneWidget);

      container
          .read(selectedMonthProvider.notifier)
          .setMonth(DateTime(2020, 1));
      await tester.pumpAndSettle();
      expect(find.text('2020年1月'), findsOneWidget);

      final earliestGesture = await tester.startGesture(
        tester.getCenter(find.text('这个月还没有账')),
      );
      await earliestGesture.moveBy(const Offset(0, -120));
      await tester.pump();
      expect(find.text('已经是最早月份'), findsOneWidget);
      await earliestGesture.up();
      await tester.pumpAndSettle();
      expect(find.text('2020年1月'), findsOneWidget);

      container
          .read(selectedMonthProvider.notifier)
          .setMonth(DateTime(now.year, now.month + 1));
      await tester.pumpAndSettle();
      expect(find.text('${now.year}年${now.month}月'), findsOneWidget);

      container
          .read(selectedMonthProvider.notifier)
          .setMonth(DateTime(2019, 12));
      await tester.pumpAndSettle();
      expect(find.text('2020年1月'), findsOneWidget);
      expect(find.text('2019年12月'), findsNothing);
    },
  );

  testWidgets('switching month does not keep the previous month totals', (
    tester,
  ) async {
    final repo = await seededRepo();
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1, 8, 12);
    await AddManualEntry(repo, FixedClock(now)).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '88.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '上月商户',
        note: '',
        occurredAt: previous,
      ),
    );
    await pumpHome(tester, repo);
    expect(find.text('12.50'), findsWidgets);
    expect(find.text('88.00'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
    );
    container
        .read(selectedMonthProvider.notifier)
        .setMonth(DateTime(previous.year, previous.month));
    await tester.pumpAndSettle();

    expect(find.text('${previous.year}年${previous.month}月'), findsOneWidget);
    expect(find.text('上月商户'), findsOneWidget);
    expect(find.text('88.00'), findsWidgets);
    expect(find.text('12.50'), findsNothing);
    expect(find.text('测试商户'), findsNothing);
  });

  testWidgets(
    'selection mode can select all bills including those not yet scrolled in',
    (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      final now = DateTime.now();
      for (var i = 0; i < 21; i++) {
        await AddManualEntry(repo, FixedClock(now)).call(
          AddManualEntryCommand(
            type: TransactionType.expense,
            amountYuan: '1.00',
            accountId: 'cash',
            categoryId: 'food',
            merchant: '商户$i',
            note: '',
            occurredAt: DateTime(now.year, now.month, now.day, 12, i),
          ),
        );
      }
      await pumpHome(tester, repo);

      expect(find.text('商户20'), findsOneWidget);
      expect(find.text('商户0'), findsNothing);

      await tester.tap(find.byTooltip('选择账单'));
      await tester.pumpAndSettle();
      expect(find.text('已选 0 笔'), findsWidgets);

      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 21 笔'), findsWidgets);
    },
  );

  testWidgets('selection mode does not change month on pull', (tester) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);
    final now = DateTime.now();

    await tester.tap(find.byTooltip('选择账单'));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await gesture.moveBy(const Offset(0, -128));
    await tester.pump();
    expect(find.text('松开可查看上个月'), findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('${now.year}年${now.month}月'), findsOneWidget);
    expect(find.text('测试商户'), findsOneWidget);
  });

  testWidgets('batch delete asks for confirmation and can be cancelled', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    await tester.tap(find.byTooltip('选择账单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试商户'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 笔'), findsWidgets);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除这 1 笔账？'), findsOneWidget);
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    expect(await repo.listTransactions(), hasLength(1));
  });

  testWidgets('home batch recategorize updates the selected bill', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    await tester.tap(find.byTooltip('选择账单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试商户'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('改分类'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('交通')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();

    expect((await repo.listTransactions()).single.categoryId, 'transport');
  });

  testWidgets('empty month hides the select action', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpHome(tester, repo);

    expect(find.text('这个月还没有账'), findsOneWidget);
    expect(find.byTooltip('选择账单'), findsNothing);
    expect(find.byTooltip('搜索账单'), findsOneWidget);
  });

  testWidgets('search opens bill manage for the current month', (tester) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    await tester.tap(find.byTooltip('搜索账单'));
    await tester.pumpAndSettle();
    expect(find.text('账单整理'), findsOneWidget);
    expect(find.text('当前月'), findsOneWidget);
    expect(find.text('测试商户'), findsOneWidget);
  });

  testWidgets('system back exits selection instead of leaving the page', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    await tester.tap(find.byTooltip('选择账单'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 笔'), findsWidgets);

    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.text('今天也要记一笔'), findsOneWidget);
    expect(find.byTooltip('选择账单'), findsOneWidget);
  });

  Future<InMemoryLedgerRepository> manyBillsRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final now = DateTime.now();
    final add = AddManualEntry(repo, FixedClock(now));
    for (var i = 0; i < 16; i++) {
      await add.call(
        AddManualEntryCommand(
          type: TransactionType.expense,
          amountYuan: '10.00',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '滚动商户$i',
          note: '',
          occurredAt: DateTime(now.year, now.month, now.day, 8, i),
        ),
      );
    }
    await add.call(
      AddManualEntryCommand(
        type: TransactionType.income,
        amountYuan: '6.66',
        accountId: 'cash',
        categoryId: 'income_other',
        merchant: '兼职',
        note: '',
        occurredAt: DateTime(now.year, now.month, now.day, 9),
      ),
    );
    return repo;
  }

  testWidgets('summary card scrolls away and a compact balance line appears', (
    tester,
  ) async {
    final repo = await manyBillsRepo();
    await pumpHome(tester, repo);

    expect(find.text('本月结余'), findsOneWidget);
    expect(find.byKey(const Key('home-collapsed-summary')), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -520));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-collapsed-summary')), findsOneWidget);
    expect(find.text('结余 -153.34  ·  收入 6.66  ·  支出 160.00'), findsOneWidget);
    final summaryFinder = find.text('本月结余');
    if (summaryFinder.evaluate().isNotEmpty) {
      expect(
        tester.getBottomLeft(summaryFinder).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(const Key('home-collapsed-summary'))).dy,
        ),
      );
    }

    await tester.drag(find.byType(ListView), const Offset(0, 520));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-collapsed-summary')), findsNothing);
    expect(find.text('本月结余'), findsOneWidget);
  });

  testWidgets('empty month keeps the summary card and hides the compact line', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpHome(tester, repo);

    expect(find.text('这个月还没有账'), findsOneWidget);
    expect(find.text('本月结余'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-collapsed-summary')), findsNothing);
    expect(find.text('本月结余'), findsOneWidget);
  });

  testWidgets('summary card top padding matches the side padding', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    final card = tester.getRect(find.byKey(const Key('home-summary-card')));
    final title = tester.getRect(find.text('本月结余'));
    expect(title.top - card.top, closeTo(title.left - card.left, 1.5));
  });

  testWidgets('privacy toggle hides home amounts until turned off', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo);

    expect(find.text('12.50'), findsWidgets);
    expect(find.byKey(const Key('privacy-toggle')), findsOneWidget);

    await tester.tap(find.byKey(const Key('privacy-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('****'), findsWidgets);
    expect(find.text('12.50'), findsNothing);
    expect(find.text('-12.50'), findsNothing);

    await tester.tap(find.byKey(const Key('privacy-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('12.50'), findsWidgets);
    expect(find.text('****'), findsNothing);
  });

  testWidgets('selection actions stay usable on a narrow phone', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpHome(tester, repo, physicalSize: const Size(720, 1280));
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.tap(find.byTooltip('选择账单'));
    await tester.pumpAndSettle();
    expect(find.text('改分类'), findsOneWidget);
    expect(find.text('改支付方式'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
