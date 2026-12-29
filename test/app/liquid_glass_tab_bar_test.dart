import 'package:bookkeeping/app/di/providers.dart';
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
    final gap = viewHeight - tab.bottom;
    expect(gap, lessThan(32));
    expect(gap, greaterThan(20));
  });
}
