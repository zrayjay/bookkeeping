import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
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
  testWidgets('mine page groups ledger, assistant, data and app items', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(
              const ModelSettings(
                enabled: true,
                baseUrl: 'https://example.com/v1',
                apiKey: 'test-key',
                model: 'demo-model',
              ),
            ),
          ),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(
            InMemoryChatHistoryStore(),
          ),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          assistantProfileStoreProvider.overrideWithValue(
            InMemoryAssistantProfileStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();

    expect(find.text('账本'), findsOneWidget);
    expect(find.text('待确认'), findsNothing);
    expect(
      tester.getTopLeft(find.text('账本')).dy,
      lessThan(tester.getTopLeft(find.text('分类管理')).dy),
    );
    expect(
      tester.getTopLeft(find.text('分类管理')).dy,
      lessThan(tester.getTopLeft(find.text('支付方式')).dy),
    );
    expect(
      tester.getTopLeft(find.text('支付方式')).dy,
      lessThan(tester.getTopLeft(find.text('导入记录')).dy),
    );
    expect(
      tester.getTopLeft(find.text('导入记录')).dy,
      lessThan(tester.getTopLeft(find.text('账单整理')).dy),
    );
    await tester.scrollUntilVisible(find.text('分类预算'), 240);
    expect(
      tester.getTopLeft(find.text('账单整理')).dy,
      lessThan(tester.getTopLeft(find.text('周期账')).dy),
    );
    expect(
      tester.getTopLeft(find.text('周期账')).dy,
      lessThan(tester.getTopLeft(find.text('分类预算')).dy),
    );
    await tester.scrollUntilVisible(find.text('助手'), 240);
    expect(find.text('助手'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('常见问题'), 240);
    expect(find.text('小账'), findsNothing);
    expect(find.text('助手名字'), findsNothing);
    expect(
      tester.getTopLeft(find.text('助手')).dy,
      lessThan(tester.getTopLeft(find.text('常见问题')).dy),
    );
    expect(
      tester.getTopLeft(find.text('常见问题')).dy,
      lessThan(tester.getTopLeft(find.text('AI 技能')).dy),
    );
    await tester.scrollUntilVisible(find.text('模型识别'), 240);
    expect(
      tester.getTopLeft(find.text('AI 技能')).dy,
      lessThan(tester.getTopLeft(find.text('模型识别')).dy),
    );

    expect(find.text('识别'), findsNothing);
    expect(find.text('截图记账'), findsNothing);
    expect(find.text('识别方式'), findsNothing);

    await tester.scrollUntilVisible(find.text('数据'), 240);
    expect(
      tester.getTopLeft(find.text('模型识别')).dy,
      lessThan(tester.getTopLeft(find.text('数据')).dy),
    );
    expect(
      tester.getTopLeft(find.text('导入账单')).dy,
      lessThan(tester.getTopLeft(find.text('数据迁移')).dy),
    );
    await tester.scrollUntilVisible(find.text('导出流水'), 240);
    expect(
      tester.getTopLeft(find.text('数据迁移')).dy,
      lessThan(tester.getTopLeft(find.text('自动备份')).dy),
    );
    expect(
      tester.getTopLeft(find.text('自动备份')).dy,
      lessThan(tester.getTopLeft(find.text('导出流水')).dy),
    );

    await tester.scrollUntilVisible(find.text('使用许可'), 240);
    expect(find.text('应用'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('版本更新')).dy,
      lessThan(tester.getTopLeft(find.text('运行日志')).dy),
    );
    expect(
      tester.getTopLeft(find.text('运行日志')).dy,
      lessThan(tester.getTopLeft(find.text('使用许可')).dy),
    );
  });

  testWidgets('privacy switch hides amounts from the mine page', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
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
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-privacy-switch')),
      240,
    );
    await tester.ensureVisible(find.byKey(const Key('settings-privacy-switch')));
    await tester.pumpAndSettle();

    expect(find.text('隐藏金额'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-privacy-switch')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    expect(find.text('****'), findsWidgets);
  });
}
