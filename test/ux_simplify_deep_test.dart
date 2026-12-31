import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/app_overlays.dart';
import 'package:bookkeeping/app/widgets/app_widgets.dart';
import 'package:bookkeeping/application/ledger/account_commands.dart';
import 'package:bookkeeping/application/ledger/category_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/core/widgets/loading/button_loading.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/ports/model_catalog.dart';
import 'package:bookkeeping/domain/chat/entities/chat_faq.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/features/chat/chat_faqs_page.dart';
import 'package:bookkeeping/features/home/home_page.dart';
import 'package:bookkeeping/features/ledger/ledger_manage_page.dart';
import 'package:bookkeeping/features/ledger/widgets/account_pick_sheet.dart';
import 'package:bookkeeping/features/ledger/widgets/category_pick_sheet.dart';
import 'package:bookkeeping/features/settings/categories_page.dart';
import 'package:bookkeeping/features/settings/model_settings_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

class _FakeCatalog implements ModelCatalog {
  int calls = 0;

  @override
  Future<Result<List<String>>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    calls += 1;
    return const Success(['alpha-model', 'beta-model']);
  }
}

void _noop() {}

void main() {
  final today = DateTime.now();
  final todayDate = DateTime(today.year, today.month, today.day);
  final yesterday = todayDate.subtract(const Duration(days: 1));
  final dayFmt = DateFormat('yyyy-MM-dd');

  Future<void> setPhone(WidgetTester tester, {Size size = const Size(1080, 2400)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpFaqs(
    WidgetTester tester,
    InMemoryChatFaqStore store, {
    Size size = const Size(1080, 2400),
  }) async {
    await setPhone(tester, size: size);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatFaqStoreProvider.overrideWithValue(store)],
        child: MaterialApp(theme: AppTheme.light(), home: const ChatFaqsPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpHome(
    WidgetTester tester,
    InMemoryLedgerRepository repo, {
    Size size = const Size(1080, 2400),
  }) async {
    await setPhone(tester, size: size);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          assistantProfileStoreProvider.overrideWithValue(InMemoryAssistantProfileStore()),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          chatHistoryStoreProvider.overrideWithValue(InMemoryChatHistoryStore()),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: HomePage(pendingCount: 0, onOpenInbox: _noop)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpManage(
    WidgetTester tester,
    InMemoryLedgerRepository repo, {
    Size size = const Size(1080, 2400),
  }) async {
    await setPhone(tester, size: size);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ledgerRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(theme: AppTheme.light(), home: const LedgerManagePage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpCategories(WidgetTester tester, InMemoryLedgerRepository repo) async {
    await setPhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          recurringRuleRepositoryProvider.overrideWithValue(InMemoryRecurringRuleRepository()),
          categoryBudgetStoreProvider.overrideWithValue(InMemoryCategoryBudgetStore()),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const CategoriesPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpModel(
    WidgetTester tester, {
    InMemoryModelSettingsStore? store,
    InMemoryModelCatalogCache? cache,
    ModelCatalog? catalog,
    Size size = const Size(1080, 2400),
  }) async {
    await setPhone(tester, size: size);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelSettingsStoreProvider.overrideWithValue(store ?? InMemoryModelSettingsStore()),
          modelCatalogCacheProvider.overrideWithValue(cache ?? InMemoryModelCatalogCache()),
          modelCatalogProvider.overrideWithValue(catalog ?? _FakeCatalog()),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const ModelSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<InMemoryLedgerRepository> seededRepo({
    DateTime? olderAt,
    bool withTransfer = false,
  }) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(today);
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '16.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '今日外卖',
        note: '',
        occurredAt: DateTime(today.year, today.month, today.day, 12),
      ),
    );
    if (olderAt != null) {
      await AddManualEntry(repo, clock).call(
        AddManualEntryCommand(
          type: TransactionType.expense,
          amountYuan: '9.00',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '昨日咖啡',
          note: '',
          occurredAt: olderAt,
        ),
      );
    }
    if (withTransfer) {
      await AddManualEntry(repo, clock).call(
        AddManualEntryCommand(
          type: TransactionType.transfer,
          amountYuan: '20.00',
          accountId: 'cash',
          counterAccountId: 'bank',
          categoryId: 'food',
          merchant: '转到银行卡',
          note: '',
          occurredAt: DateTime(today.year, today.month, today.day, 8),
        ),
      );
    }
    return repo;
  }

  Future<DateRangeSelection?> openRangeSheet(
    WidgetTester tester, {
    required DateTime from,
    required DateTime to,
    DateTime? firstDate,
    DateTime? lastDate,
    Size size = const Size(1080, 2400),
  }) async {
    DateRangeSelection? picked;
    await setPhone(tester, size: size);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showDateRangePickerSheet(
                context,
                from: from,
                to: to,
                firstDate: firstDate ?? DateTime(2020),
                lastDate: lastDate ?? todayDate,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return picked;
  }

  group('常见问题', () {
    testWidgets('empty list can add the first question', (tester) async {
      final store = InMemoryChatFaqStore(const []);
      await pumpFaqs(tester, store);

      expect(find.text('还没有常见问题'), findsOneWidget);
      expect(find.byTooltip('更多'), findsNothing);
      await tester.tap(find.text('新增问题'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '今天花了多少');
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();

      expect(find.text('今天花了多少'), findsOneWidget);
      expect((await store.load()).single.text, '今天花了多少');
    });

    testWidgets('cancel edit and reject empty or duplicate text', (tester) async {
      final store = InMemoryChatFaqStore();
      await pumpFaqs(tester, store);

      await tester.tap(find.text('这个月花了多少'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '改了一半');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect((await store.load()).first.text, '这个月花了多少');

      await tester.tap(find.text('新增问题'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      expect(find.text('请填写常见问题'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '这个月花了多少');
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      expect(find.text('已有相同的常见问题'), findsOneWidget);
    });

    testWidgets('minus cancel keeps the question and last delete shows empty', (tester) async {
      final store = InMemoryChatFaqStore([
        const ChatFaq(id: 'only', text: '只剩一条', sortOrder: 1),
      ]);
      await pumpFaqs(tester, store);

      await tester.tap(find.byTooltip('删除常见问题'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('只剩一条'), findsOneWidget);

      await tester.tap(find.byTooltip('删除常见问题'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('还没有常见问题'), findsOneWidget);
      expect(await store.load(), isEmpty);
    });

    testWidgets('open swipe closes on tap instead of editing', (tester) async {
      final store = InMemoryChatFaqStore();
      await pumpFaqs(tester, store);

      await tester.drag(find.text('这个月花了多少'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(find.text('删除'), findsOneWidget);

      await tester.tap(find.text('这个月花了多少'));
      await tester.pumpAndSettle();
      expect(find.text('修改常见问题'), findsNothing);
      expect(find.text('删除'), findsNothing);

      await tester.tap(find.text('这个月花了多少'));
      await tester.pumpAndSettle();
      expect(find.text('修改常见问题'), findsOneWidget);
    });

    testWidgets('reset restores defaults after custom edits', (tester) async {
      final store = InMemoryChatFaqStore([
        const ChatFaq(id: 'custom', text: '自定义问题', sortOrder: 1),
      ]);
      await pumpFaqs(tester, store);

      await tester.tap(find.byTooltip('恢复默认'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('自定义问题'), findsOneWidget);

      await tester.tap(find.byTooltip('恢复默认'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复'));
      await tester.pumpAndSettle();
      expect(find.text('这个月花了多少'), findsOneWidget);
      expect(find.text('自定义问题'), findsNothing);
    });

    testWidgets('whitespace is rejected, edit save persists, and swipe delete confirms', (tester) async {
      final store = InMemoryChatFaqStore();
      await pumpFaqs(tester, store);

      await tester.tap(find.text('新增问题'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      expect(find.text('请填写常见问题'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      await tester.tap(find.text('这个月花了多少'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '这个月餐饮花了多少');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('这个月餐饮花了多少'), findsOneWidget);
      expect((await store.load()).any((item) => item.text == '这个月餐饮花了多少'), isTrue);

      await tester.drag(find.text('这个月餐饮花了多少'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除这条常见问题？'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('这个月餐饮花了多少'), findsNothing);
      expect((await store.load()).any((item) => item.text == '这个月餐饮花了多少'), isFalse);
    });

    testWidgets('reorder still works and narrow phone has no overflow', (tester) async {
      final store = InMemoryChatFaqStore();
        tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [chatFaqStoreProvider.overrideWithValue(store)],
          child: MaterialApp(theme: AppTheme.light(), home: const ChatFaqsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final handle = find.descendant(
        of: find.ancestor(of: find.text('这个月花了多少'), matching: find.byType(Row)),
        matching: find.byIcon(Icons.drag_indicator_rounded),
      );
      final start = tester.getCenter(handle);
      final gesture = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveTo(start + const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();

      final faqs = await store.load();
      expect(faqs.first.text, isNot('这个月花了多少'));
      expect(faqs.any((item) => item.text == '这个月花了多少'), isTrue);
    });
  });

  group('首页账单', () {
    testWidgets('tap opens editor and selection tap only toggles', (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);

      await tester.tap(find.text('今日外卖'));
      await tester.pumpAndSettle();
      expect(find.text('保存修改'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('选择账单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('今日外卖'));
      await tester.pumpAndSettle();
      expect(find.text('已选 1 笔'), findsWidgets);
      expect(find.text('保存修改'), findsNothing);
    });

    testWidgets('swipe still deletes after long-press menu is gone', (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);

      await tester.longPress(find.text('今日外卖'));
      await tester.pumpAndSettle();
      expect(find.text('修改'), findsNothing);
      expect(find.text('删除这笔账？'), findsNothing);
      if (find.text('保存修改').evaluate().isNotEmpty) {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      await tester.drag(find.text('今日外卖'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除').last);
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsNothing);
    });

    testWidgets('open swipe closes on tap and selection mode cannot swipe delete', (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);

      await tester.drag(find.text('今日外卖'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(find.text('删除'), findsOneWidget);
      await tester.tap(find.text('今日外卖'));
      await tester.pumpAndSettle();
      expect(find.text('保存修改'), findsNothing);
      expect(find.text('删除'), findsNothing);

      await tester.tap(find.byTooltip('选择账单'));
      await tester.pumpAndSettle();
      await tester.drag(find.text('今日外卖'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(find.text('删除这笔账？'), findsNothing);
      expect(find.text('已选 0 笔'), findsWidgets);
    });

    testWidgets('home batch reaccount taps a method and can cancel', (tester) async {
      final repo = await seededRepo();
      await pumpHome(tester, repo);

      await tester.tap(find.byTooltip('选择账单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('今日外卖'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('改支付方式'));
      await tester.pumpAndSettle();
      expect(find.text('下一步'), findsNothing);
      await tester.tap(find.text('微信'));
      await tester.pumpAndSettle();
      expect(find.textContaining('将 1 笔改到 微信'), findsOneWidget);
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();
      expect((await repo.listTransactions()).single.accountId, 'cash');

      await tester.tap(find.text('改支付方式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('微信'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect((await repo.listTransactions()).single.accountId, 'wechat');
    });
  });

  group('分类管理', () {
    testWidgets('builtin and income custom rows edit on tap without a gear', (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await SaveCategory(repo).call(name: '兼职', type: TransactionType.income, iconKey: 'game');
      await pumpCategories(tester, repo);

      expect(find.byIcon(Icons.settings_outlined), findsNothing);
      await tester.tap(find.text('餐饮'));
      await tester.pumpAndSettle();
      expect(find.text('编辑分类'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('收入'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('兼职（自定义）'));
      await tester.pumpAndSettle();
      expect(find.text('编辑分类'), findsOneWidget);
      expect(find.text('兼职'), findsWidgets);
    });

    testWidgets('add still works, swipe delete confirms, and last income category stays', (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await pumpCategories(tester, repo);

      await tester.tap(find.text('+ 添加分类'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '宠物');
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('宠物（自定义）'), 200);
      expect(find.text('宠物（自定义）'), findsOneWidget);

      await tester.drag(find.text('宠物（自定义）'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除「宠物」？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('宠物（自定义）'), findsOneWidget);

      await tester.tap(find.text('收入'));
      await tester.pumpAndSettle();
      final incomeNames = (await repo.listCategories())
          .where((item) => item.type == TransactionType.income)
          .map((item) => item.name)
          .toList();
      expect(incomeNames, isNotEmpty);
      for (final name in incomeNames.where((item) => item != incomeNames.last)) {
        final delete = find.descendant(
          of: find.ancestor(of: find.text(name), matching: find.byType(Row)),
          matching: find.byTooltip('删除分类'),
        );
        await tester.scrollUntilVisible(delete, 120);
        await tester.tap(delete);
        await tester.pumpAndSettle();
        await tester.tap(find.text('删除'));
        await tester.pumpAndSettle();
      }
      final lastName = incomeNames.last;
      final lastDelete = find.descendant(
        of: find.ancestor(of: find.text(lastName), matching: find.byType(Row)),
        matching: find.byTooltip('删除分类'),
      );
      await tester.tap(lastDelete);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('至少保留一个收入分类'), findsOneWidget);
      expect(
        (await repo.listCategories()).where((item) => item.type == TransactionType.income),
        hasLength(1),
      );
    });

    testWidgets('open swipe closes on tap and last expense category stays', (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await pumpCategories(tester, repo);

      await tester.drag(find.text('餐饮'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('餐饮'));
      await tester.pumpAndSettle();
      expect(find.text('编辑分类'), findsNothing);
      expect(find.text('删除'), findsNothing);

      for (final name in ['餐饮', '交通', '日用', '购物', '居住', '医疗', '娱乐']) {
        final delete = find.descendant(
          of: find.ancestor(of: find.text(name), matching: find.byType(Row)),
          matching: find.byTooltip('删除分类'),
        );
        await tester.tap(delete);
        await tester.pumpAndSettle();
        await tester.tap(find.text('删除'));
        await tester.pumpAndSettle();
      }
      expect(find.text('其他'), findsOneWidget);
      final lastDelete = find.descendant(
        of: find.ancestor(of: find.text('其他'), matching: find.byType(Row)),
        matching: find.byTooltip('删除分类'),
      );
      await tester.tap(lastDelete);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('至少保留一个支出分类'), findsOneWidget);
      expect((await repo.listCategories()).any((item) => item.id == 'other'), isTrue);
    });
  });

  group('批量改支付方式', () {
    testWidgets('dismissing the picker leaves the bill unchanged', (tester) async {
      final repo = await seededRepo();
      await pumpManage(tester, repo);

      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('今日外卖'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('改支付方式'));
      await tester.pumpAndSettle();
      expect(find.text('下一步'), findsNothing);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect((await repo.listTransactions()).single.accountId, 'cash');
    });

    testWidgets('transfer-only selection is rejected and mixed selection skips transfer', (tester) async {
      final repo = await seededRepo(withTransfer: true);
      await pumpManage(tester, repo);

      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('转到银行卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('改支付方式'));
      await tester.pumpAndSettle();
      expect(find.text('选中的都是转账，请单笔修改'), findsOneWidget);
      expect(find.text('选择支付方式'), findsNothing);

      await tester.tap(find.text('今日外卖'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('改支付方式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('微信'));
      await tester.pumpAndSettle();
      expect(find.textContaining('转账 1 笔不会修改'), findsOneWidget);
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();

      final items = await repo.listTransactions();
      expect(items.firstWhere((item) => item.merchant == '今日外卖').accountId, 'wechat');
      expect(items.firstWhere((item) => item.merchant == '转到银行卡').accountId, 'cash');
    });

    testWidgets('empty payment methods still open a picker without overflow', (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showAppBottomSheet<void>(
                  context: context,
                  builder: (_) => const AccountPickSheet(accounts: []),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('选择支付方式'), findsOneWidget);
      expect(find.text('下一步'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('many payment methods stay reachable on a short phone', (tester) async {
      final repo = await seededRepo();
      for (var i = 1; i <= 12; i++) {
        await SaveAccount(repo).call(name: '账户$i', iconKey: 'wallet');
      }
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [ledgerRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  final accounts = await repo.listAccounts();
                  if (!context.mounted) return;
                  await showAppBottomSheet<void>(
                    context: context,
                    builder: (_) => AccountPickSheet(accounts: accounts),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('账户12'),
        80,
        scrollable: find.descendant(
          of: find.byType(AccountPickSheet),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('账户12'), findsOneWidget);
      expect(find.text('下一步'), findsNothing);
    });

    testWidgets('many categories stay reachable on a short recategorize sheet', (tester) async {
      final repo = await seededRepo();
      for (var i = 1; i <= 16; i++) {
        await SaveCategory(repo).call(name: '类$i', type: TransactionType.expense, iconKey: 'game');
      }
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [ledgerRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  final categories = (await repo.listCategories())
                      .where((item) => item.type == TransactionType.expense)
                      .toList();
                  if (!context.mounted) return;
                  await showAppBottomSheet<void>(
                    context: context,
                    builder: (_) => CategoryPickSheet(categories: categories),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('选择分类'), findsOneWidget);
      expect(find.text('下一步'), findsOneWidget);
      await tester.ensureVisible(find.text('类16'));
      await tester.pumpAndSettle();
      expect(find.text('类16'), findsOneWidget);
      expect(find.text('下一步'), findsOneWidget);
    });
  });

  testWidgets('底部弹层在键盘弹出时不溢出，底部按钮留在键盘上方', (tester) async {
    await setPhone(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240 * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              showAppBottomSheet<void>(
                context: context,
                builder: (_) => AppSheetScaffold(
                  title: '新增支付方式',
                  scrollable: true,
                  footer: const AppButton(label: '添加', filled: true, expand: true, onPressed: _noop),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const TextField(autofocus: true),
                      for (var i = 1; i <= 40; i++) SizedBox(height: 48, child: Text('选项$i')),
                    ],
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final button = tester.getRect(find.widgetWithText(AppButton, '添加'));
    final viewport = tester.getRect(find.byType(SingleChildScrollView));
    // 屏高 800、键盘 240（均为逻辑像素），弹层底边应贴在键盘上沿。
    const keyboardTop = 800.0 - 240;
    expect(tester.getRect(find.byType(AppSheetScaffold)).bottom, moreOrLessEquals(keyboardTop, epsilon: 1));
    expect(button.bottom, lessThanOrEqualTo(keyboardTop));
    expect(viewport.bottom, lessThanOrEqualTo(button.top));
    expect(find.text('添加').hitTestable(), findsOneWidget);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.widgetWithText(AppButton, '添加')), equals(button));
    final last = tester.getRect(find.text('选项40'));
    expect(last.bottom, lessThanOrEqualTo(button.top));
    expect(last.top, greaterThanOrEqualTo(viewport.top));
    expect(find.text('选项40').hitTestable(), findsOneWidget);
  });

  group('自定义日期', () {
    testWidgets('range sheet swaps inverted dates and cancel returns null', (tester) async {
      DateRangeSelection? picked;
      await setPhone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showDateRangePickerSheet(
                  context,
                  from: todayDate,
                  to: yesterday.isBefore(DateTime(2020)) ? todayDate : yesterday,
                  firstDate: DateTime(2020),
                  lastDate: todayDate,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(picked, isNull);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(picked, isNotNull);
      expect(picked!.from.isAfter(picked!.to), isFalse);
      if (yesterday.month == today.month && yesterday.year == today.year) {
        expect(dayFmt.format(picked!.from), dayFmt.format(yesterday));
        expect(dayFmt.format(picked!.to), dayFmt.format(todayDate));
      }
    });

    testWidgets('switching start and end keeps each side and hides future days', (tester) async {
      final from = DateTime(today.year, today.month, 1);
      await openRangeSheet(tester, from: from, to: todayDate);
      expect(find.text(dayFmt.format(from)), findsOneWidget);
      expect(find.text(dayFmt.format(todayDate)), findsOneWidget);
      expect(find.text('${today.day + 1}'), findsNothing);

      await tester.tap(find.text('结束'));
      await tester.pumpAndSettle();
      expect(find.text(dayFmt.format(from)), findsOneWidget);
      expect(find.text(dayFmt.format(todayDate)), findsOneWidget);

      await tester.tap(find.text('开始'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
    });

    testWidgets('narrow range sheet does not overflow', (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showDateRangePickerSheet(
                  context,
                  from: DateTime(today.year, today.month, 1),
                  to: todayDate,
                  firstDate: DateTime(2020),
                  lastDate: todayDate,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('选择日期范围'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('manage page cancel keeps previous filter and custom range filters bills', (tester) async {
      final repo = await seededRepo(olderAt: DateTime(yesterday.year, yesterday.month, yesterday.day, 9));
      await pumpManage(tester, repo);
      expect(find.text('今日外卖'), findsOneWidget);
      expect(find.text('昨日咖啡'), findsOneWidget);

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);
      expect(find.text('昨日咖啡'), findsOneWidget);

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      expect(find.text('选择日期范围'), findsOneWidget);
      expect(find.text('选择日期'), findsNothing);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);
      if (yesterday.month == today.month) {
        expect(find.text('昨日咖啡'), findsNothing);
      }

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      expect(find.text(dayFmt.format(todayDate)), findsWidgets);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);
    });

    testWidgets('leaving custom range with all restores hidden bills', (tester) async {
      final repo = await seededRepo(olderAt: DateTime(yesterday.year, yesterday.month, yesterday.day, 9));
      await pumpManage(tester, repo);

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);
      if (yesterday.month == today.month) {
        expect(find.text('昨日咖啡'), findsNothing);
      }

      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);
      expect(find.text('昨日咖啡'), findsOneWidget);
    });

    testWidgets('range sheet clamps dates outside the allowed window', (tester) async {
      DateRangeSelection? picked;
      await setPhone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showDateRangePickerSheet(
                  context,
                  from: DateTime(2018, 5, 1),
                  to: todayDate.add(const Duration(days: 3)),
                  firstDate: DateTime(2020),
                  lastDate: todayDate,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('2020-01-01'), findsOneWidget);
      expect(find.text(dayFmt.format(todayDate)), findsOneWidget);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(dayFmt.format(picked!.from), '2020-01-01');
      expect(dayFmt.format(picked!.to), dayFmt.format(todayDate));
    });

    testWidgets('reopening custom keeps the applied range and month restores bills', (tester) async {
      final repo = await seededRepo(olderAt: DateTime(yesterday.year, yesterday.month, yesterday.day, 9));
      await pumpManage(tester, repo);

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);
      if (yesterday.month == today.month) {
        expect(find.text('昨日咖啡'), findsNothing);
      }

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      expect(find.text(dayFmt.format(todayDate)), findsWidgets);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);

      await tester.tap(find.text('当前月'));
      await tester.pumpAndSettle();
      expect(find.text('今日外卖'), findsOneWidget);
      if (yesterday.month == today.month) {
        expect(find.text('昨日咖啡'), findsOneWidget);
      }
    });

    testWidgets('changing end day can invert then confirm swaps the range', (tester) async {
      if (today.day == 1) return;
      DateRangeSelection? picked;
      await setPhone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showDateRangePickerSheet(
                  context,
                  from: todayDate,
                  to: todayDate,
                  firstDate: DateTime(2020),
                  lastDate: todayDate,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('结束'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListWheelScrollView).at(2), const Offset(0, 42));
      await tester.pumpAndSettle();
      expect(find.text(dayFmt.format(yesterday)), findsWidgets);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(picked, isNotNull);
      expect(dayFmt.format(picked!.from), dayFmt.format(yesterday));
      expect(dayFmt.format(picked!.to), dayFmt.format(todayDate));
    });

    testWidgets('changing start day filters a two-day window', (tester) async {
      if (today.day == 1) return;
      final repo = await seededRepo(olderAt: DateTime(yesterday.year, yesterday.month, yesterday.day, 9));
      await pumpManage(tester, repo);

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListWheelScrollView).at(2), const Offset(0, 42));
      await tester.pumpAndSettle();
      expect(find.text(dayFmt.format(yesterday)), findsWidgets);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      expect(find.text('今日外卖'), findsOneWidget);
      expect(find.text('昨日咖啡'), findsOneWidget);
    });
  });

  group('模型识别', () {
    testWidgets('clear cache cancel keeps cache and fetch stays on page', (tester) async {
      final catalog = _FakeCatalog();
      final cache = InMemoryModelCatalogCache();
      await cache.save(
        vendorId: 'zhipu_coding',
        baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
        models: const ['glm-5.4'],
      );
      await pumpModel(
        tester,
        store: InMemoryModelSettingsStore(
          const ModelSettings(
            enabled: true,
            baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
            apiKey: 'test-key',
            model: 'glm-5.4',
            vendorId: 'zhipu_coding',
          ),
        ),
        cache: cache,
        catalog: catalog,
      );

      expect(find.byTooltip('更多'), findsNothing);
      await tester.dragUntilVisible(find.text('获取模型'), find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(find.text('获取模型'), findsOneWidget);
      await tester.dragUntilVisible(find.text('清除模型缓存'), find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除模型缓存'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(
        await cache.load(
          vendorId: 'zhipu_coding',
          baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
        ),
        ['glm-5.4'],
      );
      expect(catalog.calls, 0);
    });

    testWidgets('fetch models stays on the page and updates the dropdown', (tester) async {
      final catalog = _FakeCatalog();
      await pumpModel(
        tester,
        store: InMemoryModelSettingsStore(
          const ModelSettings(
            enabled: true,
            baseUrl: 'https://api.openai.com/v1',
            apiKey: 'test-key',
            model: '',
            vendorId: 'openai',
          ),
        ),
        catalog: catalog,
      );

      await tester.dragUntilVisible(find.text('获取模型'), find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      final callsBeforeTap = catalog.calls;
      await tester.tap(find.text('获取模型'));
      await tester.pumpAndSettle();
      expect(catalog.calls, greaterThan(callsBeforeTap));
      expect(find.text('alpha-model'), findsWidgets);
    });

    testWidgets('confirming clear cache keeps the selected model and api key', (tester) async {
      final catalog = _FakeCatalog();
      final cache = InMemoryModelCatalogCache();
      await cache.save(
        vendorId: 'zhipu_coding',
        baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
        models: const ['glm-5.4'],
      );
      final store = InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
          apiKey: 'test-key',
          model: 'glm-5.4',
          vendorId: 'zhipu_coding',
        ),
      );
      await pumpModel(tester, store: store, cache: cache, catalog: catalog);

      await tester.dragUntilVisible(find.text('清除模型缓存'), find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除模型缓存'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除'));
      await tester.pumpAndSettle();
      expect(
        await cache.load(
          vendorId: 'zhipu_coding',
          baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
        ),
        isEmpty,
      );
      expect(find.text('glm-5.4'), findsWidgets);
      expect((await store.load()).apiKey, 'test-key');
      expect(catalog.calls, 0);
    });

    testWidgets('fetch without an api key stays on the page with an error', (tester) async {
      await pumpModel(
        tester,
        store: InMemoryModelSettingsStore(
          const ModelSettings(
            enabled: false,
            baseUrl: 'https://api.openai.com/v1',
            apiKey: '',
            model: '',
            vendorId: 'openai',
          ),
        ),
      );
      await tester.dragUntilVisible(find.text('获取模型'), find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      await tester.tap(find.text('获取模型'));
      await tester.pumpAndSettle();
      expect(find.text('请先填写 API Key，再获取模型'), findsOneWidget);
      expect(find.byTooltip('更多'), findsNothing);
    });

    testWidgets('narrow model page keeps fetch and clear reachable', (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
            modelCatalogCacheProvider.overrideWithValue(InMemoryModelCatalogCache()),
            modelCatalogProvider.overrideWithValue(_FakeCatalog()),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const ModelSettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(find.text('清除模型缓存'), find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(find.text('获取模型'), findsOneWidget);
      expect(find.text('清除模型缓存'), findsOneWidget);
      expect(find.byTooltip('更多'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
