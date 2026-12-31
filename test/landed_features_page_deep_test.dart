import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/theme/app_type.dart';
import 'package:bookkeeping/app/widgets/app_overlays.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/ledger/recurring_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/recurring_rule.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_auto_backup_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_incoming_capture_source.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_local_backup_archive.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/features/ledger/recurring_page.dart';
import 'package:bookkeeping/features/settings/auto_backup_page.dart';
import 'package:bookkeeping/features/settings/category_budgets_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;
  late InMemoryRecurringRuleRepository rules;
  late InMemoryCategoryBudgetStore budgets;
  late InMemoryAutoBackupStore autoBackup;
  late InMemoryIncomingCaptureSource captures;
  late InMemoryLocalBackupArchive archive;
  final clock = FixedClock(DateTime(2026, 12, 28, 10));

  setUp(() async {
    repo = InMemoryLedgerRepository();
    rules = InMemoryRecurringRuleRepository();
    budgets = InMemoryCategoryBudgetStore();
    autoBackup = InMemoryAutoBackupStore();
    captures = InMemoryIncomingCaptureSource();
    archive = InMemoryLocalBackupArchive();
    await repo.ensureSeeded();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          clockProvider.overrideWithValue(clock),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(InMemoryChatHistoryStore()),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          assistantProfileStoreProvider.overrideWithValue(InMemoryAssistantProfileStore()),
          recurringRuleRepositoryProvider.overrideWithValue(rules),
          categoryBudgetStoreProvider.overrideWithValue(budgets),
          autoBackupStoreProvider.overrideWithValue(autoBackup),
          localBackupArchiveProvider.overrideWithValue(archive),
          modelCatalogCacheProvider.overrideWithValue(InMemoryModelCatalogCache()),
          incomingCaptureSourceProvider.overrideWithValue(captures),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('home banners open recurring and backup pages', (tester) async {
    await SaveRecurringRule(rules, repo, clock).call(
      SaveRecurringRuleCommand(
        type: TransactionType.expense,
        amountYuan: '25',
        accountId: 'cash',
        categoryId: 'housing',
        merchant: '房租',
        note: '',
        frequency: RecurringFrequency.monthly,
        startAt: DateTime(2026, 12, 28),
      ),
    );
    await pumpApp(tester);
    await autoBackup.save(
      (await autoBackup.load()).copyWith(enabled: true, intervalDays: 7),
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(ledgerTickProvider.notifier).bump();
    await tester.pumpAndSettle();

    expect(find.text('有 1 笔周期账待入账'), findsOneWidget);
    expect(find.text('账本该备份了'), findsOneWidget);

    await tester.tap(find.text('去处理'));
    await tester.pumpAndSettle();
    expect(find.text('周期账'), findsWidgets);
    expect(find.text('到期待确认'), findsOneWidget);
    expect(find.text('房租'), findsWidgets);

    await tester.tap(find.text('入账'));
    await tester.pumpAndSettle();
    expect(find.text('到期待确认'), findsNothing);
    expect(await repo.listTransactions(), hasLength(1));
  });

  testWidgets('recurring page can skip a due bill and show the empty state', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('周期账'), 240);
    await tester.tap(find.text('周期账'));
    await tester.pumpAndSettle();
    expect(find.text('还没有周期账'), findsOneWidget);

    await tester.tap(find.byTooltip('新增周期账'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '金额'), '18');
    await tester.enterText(find.widgetWithText(TextField, '商户或名称'), '会员');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('会员'), findsWidgets);
    expect(find.text('到期待确认'), findsOneWidget);

    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();
    expect(find.text('到期待确认'), findsNothing);
    expect(await repo.listTransactions(), isEmpty);
  });

  testWidgets('category budgets stay on the current month after home switches months', (tester) async {
    await budgets.save({'food': 10000});
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '50.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '十一月',
        note: '',
        occurredAt: DateTime(2026, 11, 20, 12),
      ),
    );
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '10.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '十二月',
        note: '',
        occurredAt: DateTime(2026, 12, 20, 12),
      ),
    );
    await pumpApp(tester);

    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(selectedMonthProvider.notifier).setMonth(DateTime(2026, 11));
    await tester.pumpAndSettle();

    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();
    expect(find.text('分类预算'), findsOneWidget);
    expect(find.textContaining('10.00 / 100.00'), findsOneWidget);
    expect(find.textContaining('50.00 / 100.00'), findsNothing);

    await tester.tap(find.text('管理'));
    await tester.pumpAndSettle();
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.textContaining('10.00 / 100.00'), findsOneWidget);
  });

  testWidgets('startup consumes shared images but resume does not ingest the pasteboard', (tester) async {
    captures.pasteboard = '/tmp/paste.jpg';
    await pumpApp(tester);
    expect(captures.pasteboard, '/tmp/paste.jpg');

    captures.pasteboard = '/tmp/copied.jpg';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(captures.pasteboard, '/tmp/copied.jpg');
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          clockProvider.overrideWithValue(clock),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(InMemoryChatHistoryStore()),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          assistantProfileStoreProvider.overrideWithValue(InMemoryAssistantProfileStore()),
          recurringRuleRepositoryProvider.overrideWithValue(rules),
          categoryBudgetStoreProvider.overrideWithValue(budgets),
          autoBackupStoreProvider.overrideWithValue(autoBackup),
          localBackupArchiveProvider.overrideWithValue(archive),
          modelCatalogCacheProvider.overrideWithValue(InMemoryModelCatalogCache()),
          incomingCaptureSourceProvider.overrideWithValue(captures),
        ],
        child: MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sheet and page primary buttons stretch across the content width', (tester) async {
    await pumpPage(tester, const CategoryBudgetsPage());
    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();

    final budgetButton = tester.getRect(find.widgetWithText(FilledButton, '保存'));
    final budgetField = tester.getRect(find.byType(TextField));
    expect(budgetButton.width, closeTo(budgetField.width, 1));

    await pumpPage(tester, const RecurringPage());
    await tester.tap(find.byTooltip('新增周期账'));
    await tester.pumpAndSettle();

    final recurringButton = tester.getRect(find.widgetWithText(FilledButton, '保存'));
    final recurringField = tester.getRect(find.widgetWithText(TextField, '金额'));
    expect(recurringButton.width, closeTo(recurringField.width, 1));

    await pumpPage(tester, const AutoBackupPage());
    final backupButton = tester.getRect(find.widgetWithText(FilledButton, '立即备份到本机'));
    final pageWidth = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(backupButton.width, greaterThan(pageWidth * 0.8));
  });

  testWidgets('recurring editor picks options from sheets instead of dropdowns', (tester) async {
    await pumpPage(tester, const RecurringPage());
    await tester.tap(find.byTooltip('新增周期账'));
    await tester.pumpAndSettle();

    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(find.byType(DropdownButton<RecurringFrequency>), findsNothing);

    // 选项行的字号跟随正文，不比输入框和标题更抢眼。
    // 「微信」此时只在支付方式那一行里。
    expect(find.text('微信'), findsOneWidget);
    expect(tester.widget<Text>(find.text('微信')).style?.fontSize, AppType.body);

    // 支付方式：点一行弹出选项列表，选中后回填。
    await tester.tap(find.text('支付方式'));
    await tester.pumpAndSettle();
    expect(find.text('选择支付方式'), findsOneWidget);
    await tester.tap(find.text('支付宝'));
    await tester.pumpAndSettle();
    expect(find.text('选择支付方式'), findsNothing);
    expect(find.text('支付宝'), findsOneWidget);

    // 重复：同样用选项列表。
    await tester.tap(find.text('重复'));
    await tester.pumpAndSettle();
    expect(find.text('选择重复方式'), findsOneWidget);
    // 编辑页本身也是 AppSheetScaffold，这里只取最上层（选项列表）那一个。
    final optionSheet = find.byType(AppSheetScaffold).last;
    for (final label in ['每天', '每周', '每月', '每年']) {
      expect(
        find.descendant(of: optionSheet, matching: find.text(label)),
        findsOneWidget,
      );
    }
    // 当前值在弹层里有勾选标记。
    expect(
      find.descendant(of: optionSheet, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    await tester.tap(find.text('每周'));
    await tester.pumpAndSettle();
    expect(find.text('每周'), findsOneWidget);
    expect(find.text('选择重复方式'), findsNothing);

    // 转账会多出「转入方式」。
    await tester.tap(find.text('转账'));
    await tester.pumpAndSettle();
    expect(find.text('转出方式'), findsOneWidget);
    expect(find.text('转入方式'), findsOneWidget);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recurring editor greys out the from account in the target sheet', (
    tester,
  ) async {
    await pumpPage(tester, const RecurringPage());
    await tester.tap(find.byTooltip('新增周期账'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('转账'));
    await tester.pumpAndSettle();

    // 选项弹层里某一行的可点状态。
    ListTile? rowIn(Finder sheet, String label) {
      final rows = find.descendant(of: sheet, matching: find.byType(ListTile));
      for (final row in tester.widgetList<ListTile>(rows)) {
        if ((row.title as Text).data == label) return row;
      }
      return null;
    }

    // 默认从微信转出：转入列表里微信还在，但置灰、点不动。
    expect(find.text('微信'), findsOneWidget);
    await tester.tap(find.text('转入方式'));
    await tester.pumpAndSettle();
    expect(find.text('选择转入方式'), findsOneWidget);
    final sheet = find.byType(AppSheetScaffold).last;
    expect(rowIn(sheet, '微信')!.onTap, isNull);
    expect(rowIn(sheet, '支付宝')!.onTap, isNotNull);
    // 置灰的行文字是灰色，其余照常。
    Color? textColor(Finder sheet, String label) =>
        (rowIn(sheet, label)!.title as Text).style?.color;
    expect(textColor(sheet, '微信'), AppTheme.muted);
    expect(textColor(sheet, '支付宝'), AppTheme.ink);
    await tester.tap(find.descendant(of: sheet, matching: find.text('微信')));
    await tester.pumpAndSettle();
    // 点置灰的行：弹层不关，什么都没选。
    expect(find.text('选择转入方式'), findsOneWidget);
    expect(find.text('请选择'), findsOneWidget);
    await tester.tap(find.descendant(of: sheet, matching: find.text('支付宝')));
    await tester.pumpAndSettle();
    expect(find.text('选择转入方式'), findsNothing);

    // 填好金额。此时转出微信、转入支付宝，是一笔合法的转账。
    await tester.enterText(find.byType(TextField).first, '12.00');

    // 把转出改成支付宝：原来选的转入正好是它自己，要清掉。
    await tester.tap(find.text('转出方式'));
    await tester.pumpAndSettle();
    final fromSheet = find.byType(AppSheetScaffold).last;
    await tester.tap(find.descendant(of: fromSheet, matching: find.text('支付宝')));
    await tester.pumpAndSettle();
    expect(find.text('选择转出方式'), findsNothing);
    expect(find.text('请选择'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('转账需要选择不同的转入方式'), findsOneWidget);

    // 转入列表里四行都在，置灰的换成了支付宝。
    await tester.tap(find.text('转入方式'));
    await tester.pumpAndSettle();
    final second = find.byType(AppSheetScaffold).last;
    for (final name in ['微信', '支付宝', '现金', '银行卡']) {
      expect(rowIn(second, name), isNotNull);
    }
    expect(rowIn(second, '支付宝')!.onTap, isNull);
    expect(rowIn(second, '微信')!.onTap, isNotNull);
    await tester.tap(find.descendant(of: second, matching: find.text('现金')));
    await tester.pumpAndSettle();
    expect(find.text('选择转入方式'), findsNothing);

    // 选好之后能存下来。
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('新增周期账'), findsNothing);
    final saved = await rules.list();
    expect(saved, hasLength(1));
    expect(saved.single.accountId, 'alipay');
    expect(saved.single.counterAccountId, 'cash');
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto backup page can enable reminders and list a forced backup', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('自动备份'), 240);
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动备份'));
    await tester.pumpAndSettle();
    expect(find.text('到期自动备份'), findsOneWidget);
    expect(find.text('还没有本地备份文件。'), findsOneWidget);

    await tester.tap(find.text('立即备份到本机'));
    await tester.pumpAndSettle();
    expect(find.text('还没有本地备份文件。'), findsNothing);
    expect(await archive.list(), hasLength(1));
    expect((await autoBackup.load()).lastBackupAt, DateTime(2026, 12, 28, 10));
  });
}
