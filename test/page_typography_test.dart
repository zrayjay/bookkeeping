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
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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

  double textSize(WidgetTester tester, String label) {
    return tester.widget<Text>(find.text(label).first).style!.fontSize!;
  }

  testWidgets('tab titles and home month use compact page type', (tester) async {
    await pumpApp(tester);

    final now = DateTime.now();
    expect(textSize(tester, '${now.year}年${now.month}月'), 22);

    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();
    expect(textSize(tester, '分析'), 22);
    expect(textSize(tester, '每月明细'), 16);

    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();
    expect(textSize(tester, '资产'), 22);

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(textSize(tester, '我的'), 22);
  });
}
