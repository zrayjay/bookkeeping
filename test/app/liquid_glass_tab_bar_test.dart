import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/widgets/floating_tab_bar_layout.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(InMemoryChatHistoryStore()),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          assistantProfileStoreProvider.overrideWithValue(InMemoryAssistantProfileStore()),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tab bar keeps five tabs, icon size and glass lens', (tester) async {
    await pumpApp(tester);

    expect(find.text('首页'), findsWidgets);
    expect(find.text('分析'), findsOneWidget);
    expect(find.text('记账'), findsOneWidget);
    expect(find.text('资产'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);
    expect(find.byKey(const ValueKey('liquid-glass-lens')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('liquid-glass-lens')),
        matching: find.byType(ClipRSuperellipse),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('liquid-glass-lens')),
        matching: find.byType(ClipOval),
      ),
      findsNothing,
    );

    final homeIcon = tester.widget<Icon>(find.byIcon(Icons.home_rounded));
    expect(homeIcon.size, 24);

    final lens = tester.getRect(find.byKey(const ValueKey('liquid-glass-lens')));
    expect(lens.height, 50);
    expect(lens.top, greaterThan(0));
  });

  testWidgets('glass lens moves when switching tabs without changing labels', (tester) async {
    await pumpApp(tester);

    final start = tester.getRect(find.byKey(const ValueKey('liquid-glass-lens')));
    await tester.tap(find.text('分析'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    final mid = tester.getRect(find.byKey(const ValueKey('liquid-glass-lens')));
    await tester.pumpAndSettle();
    final end = tester.getRect(find.byKey(const ValueKey('liquid-glass-lens')));

    expect(find.text('分析'), findsWidgets);
    expect(mid.left, greaterThan(start.left));
    expect(end.left, greaterThan(start.left));
    expect(end.height, start.height);
    expect(find.byIcon(Icons.pie_chart_rounded), findsOneWidget);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget);
  });

  testWidgets('tab bar sits close to the bottom safe area', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(bottom: 102);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    await pumpApp(tester);

    final tab = tester.getRect(find.byKey(const Key('app-tab-bar')));
    final viewHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final safeBottom = tester.view.padding.bottom / tester.view.devicePixelRatio;
    final gap = viewHeight - tab.bottom;

    // Tab 栏压进安全区 12px，但不贴到屏幕底边。
    expect(gap, FloatingTabBarLayout.bottomInset(safeBottom));
    expect(gap, 22);
    expect(gap, greaterThan(FloatingTabBarLayout.float));
  });

  testWidgets('tab bar floats above the bottom edge without a safe area', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);

    final tab = tester.getRect(find.byKey(const Key('app-tab-bar')));
    final viewHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    expect(viewHeight - tab.bottom, FloatingTabBarLayout.float);
    expect(viewHeight - tab.top, FloatingTabBarLayout.height + FloatingTabBarLayout.float);
  });

  testWidgets('home content and selection bar follow the tab bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(bottom: 102);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 30, 9));
    for (var day = 1; day <= 12; day++) {
      await AddManualEntry(repo, clock).call(
        AddManualEntryCommand(
          type: TransactionType.expense,
          amountYuan: '12.00',
          accountId: 'cash',
          categoryId: 'food',
          merchant: '面馆 $day',
          note: '',
          occurredAt: DateTime(2026, 12, day, 12),
        ),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(InMemoryChatHistoryStore()),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          assistantProfileStoreProvider.overrideWithValue(InMemoryAssistantProfileStore()),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
          clockProvider.overrideWithValue(clock),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    final tab = tester.getRect(find.byKey(const Key('app-tab-bar')));
    final viewHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final safeBottom = tester.view.padding.bottom / tester.view.devicePixelRatio;

    // 滚到底后，最后一笔账要完整露在 Tab 栏上方。
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    final lastRow = tester.getRect(find.text('面馆 1').last);
    expect(lastRow.bottom, lessThanOrEqualTo(tab.top));

    // 选择栏贴在 Tab 栏上方，不与 Tab 栏重叠。
    await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('选择账单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('面馆 12'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 笔'), findsWidgets);
    final selectionBar = tester.getRect(find.text('改分类').last);
    final selectionDelete = tester.getRect(find.text('删除').last);
    expect(selectionBar.bottom, lessThanOrEqualTo(tab.top));
    expect(selectionDelete.bottom, lessThanOrEqualTo(tab.top));
    expect(
      tab.top - selectionBar.bottom,
      greaterThanOrEqualTo(FloatingTabBarLayout.floatingGap),
    );
    expect(
      viewHeight - tab.bottom,
      FloatingTabBarLayout.bottomInset(safeBottom),
    );
  });
}
