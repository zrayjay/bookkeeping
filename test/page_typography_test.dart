import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_type.dart';
import 'package:bookkeeping/app/widgets/app_widgets.dart';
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
  Future<void> pumpApp(WidgetTester tester, {bool withBill = false}) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    if (withBill) {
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
    }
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
    expect(textSize(tester, '${now.year}年${now.month}月'), 18);

    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();
    expect(textSize(tester, '分析'), 18);
    expect(
      tester.widgetList<Text>(find.byType(Text)).any((text) => text.style?.fontSize == 22),
      isTrue,
    );
    expect(find.text('每月明细'), findsNothing);
    expect(
      tester.widgetList<Text>(find.byType(Text)).any((text) => text.style?.fontSize == 22),
      isTrue,
    );

    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();
    expect(textSize(tester, '资产'), 18);
    expect(
      tester.widgetList<Text>(find.byType(Text)).any((text) => text.style?.fontSize == 22),
      isTrue,
    );

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(textSize(tester, '我的'), 18);

    await tester.tap(find.text('记账'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记一笔'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).first).style?.fontSize, 28);
  });

  testWidgets('home bill amounts follow the shared type scale', (tester) async {
    await pumpApp(tester, withBill: true);

    expect(textSize(tester, '本月结余'), AppType.caption);
    expect(
      tester.widget<Text>(find.text('本月结余')).style!.fontSize,
      lessThan(22),
    );

    final balance = tester.widgetList<Text>(find.byType(Text)).firstWhere((text) {
      return text.style?.fontSize == 22;
    });
    expect(balance.style!.fontWeight, FontWeight.w700);

    final rowFinder = find.byType(LedgerRow).first;
    final rowTexts = tester.widgetList<Text>(
      find.descendant(of: rowFinder, matching: find.byType(Text)),
    ).toList();
    expect(rowTexts, hasLength(greaterThanOrEqualTo(3)));
    expect(rowTexts.first.style!.fontSize, 14);
    expect(rowTexts[1].style!.fontSize, AppType.caption);
    expect(rowTexts.last.style!.fontSize, 14);
  });
}
