import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app boots to ledger shell', (tester) async {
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
    expect(find.text('首页'), findsWidgets);
    expect(find.text('收入'), findsOneWidget);
    expect(find.text('支出'), findsOneWidget);
    expect(find.byTooltip('小账'), findsNothing);
    expect(find.text('记一笔'), findsNothing);
    expect(find.text('截图记账'), findsNothing);
    expect(find.text('记账'), findsOneWidget);

    await tester.tap(find.text('记账'));
    await tester.pumpAndSettle();
    expect(find.text('快速记账'), findsOneWidget);
    expect(find.text('选择记账方式'), findsOneWidget);
    expect(find.text('记一笔'), findsOneWidget);
    expect(find.text('手动记录收支'), findsOneWidget);
    expect(find.text('截图记账'), findsOneWidget);
    expect(find.text('相册多选识别'), findsOneWidget);
    expect(find.text('拍照记账'), findsOneWidget);
    expect(find.text('拍下账单后识别'), findsOneWidget);
    expect(find.text('识别最新截图'), findsOneWidget);
    expect(find.text('小账'), findsNothing);
    expect(find.text('取消'), findsNothing);
    expect(find.byIcon(Icons.add_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.home_rounded), findsNothing);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget);
    await tester.tapAt(const Offset(24, 80));
    await tester.pumpAndSettle();
    expect(find.text('快速记账'), findsNothing);
    expect(find.text('记一笔'), findsNothing);
    expect(find.text('截图记账'), findsNothing);
    expect(find.text('拍照记账'), findsNothing);
    expect(find.text('识别最新截图'), findsNothing);
    expect(find.text('选择月份'), findsNothing);

    await tester.tap(find.text('记账'));
    await tester.pumpAndSettle();
    expect(find.text('记一笔'), findsOneWidget);
    await tester.tap(find.text('记账'));
    await tester.pumpAndSettle();
    expect(find.text('记一笔'), findsNothing);
    expect(find.text('截图记账'), findsNothing);
    expect(find.text('拍照记账'), findsNothing);
    expect(find.text('识别最新截图'), findsNothing);
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.calendar_month_rounded), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);

    final monthLabel = find.textContaining('年');
    final monthRect = tester.getRect(monthLabel);
    await tester.tapAt(Offset(monthRect.right + 80, monthRect.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('选择月份'), findsNothing);

    await tester.tap(monthLabel);
    await tester.pumpAndSettle();
    expect(find.text('选择月份'), findsOneWidget);
  });
}
