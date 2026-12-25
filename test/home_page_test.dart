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
            body: HomePage(pendingCount: pendingCount, onOpenInbox: onOpenInbox),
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

  testWidgets('pending hint uses icon and stays clear of the assistant button', (
    tester,
  ) async {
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
  });
}
