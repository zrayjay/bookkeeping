import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/core/error/app_failure.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/chat/entities/chat_completion.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_tool.dart';
import 'package:bookkeeping/domain/chat/ports/model_chat_client.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/features/chat/widgets/chat_composer.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailingChatClient implements ModelChatClient {
  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    return const Failure(AppFailure(FailureCode.modelFailed, '聊天超时，请检查网络后重试'));
  }
}

class _FakeChatClient implements ModelChatClient {
  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    return const Success(
      ChatCompletion(
        content:
            '{"intent":"query","reply":"这是本月计算结果。","query":{"period":"month","type":"all"}}',
      ),
    );
  }
}

void main() {
  testWidgets('chat entry stays hidden until model recognition is ready', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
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

    expect(find.byTooltip('小账'), findsNothing);

    await tester.tap(find.text('记账'));
    await tester.pumpAndSettle();
    expect(find.text('小账'), findsNothing);

    await tester.tapAt(const Offset(24, 80));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('小账'), findsNothing);
  });

  testWidgets('ready model shows chat entry and opens the chat page', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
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

    expect(find.byTooltip('小账'), findsOneWidget);
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    expect(find.text('小账'), findsWidgets);
    expect(find.text('账本查询'), findsOneWidget);
    expect(find.byTooltip('AI 技能'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('记账'));
    await tester.pumpAndSettle();
    expect(find.text('小账'), findsOneWidget);
    await tester.tap(find.text('小账'));
    await tester.pumpAndSettle();
    expect(find.text('小账'), findsWidgets);
    expect(find.text('demo-model'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '这个月花了多少');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.byTooltip('发送'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.text('这个月花了多少'), findsWidgets);
    expect(find.text('这是本月计算结果。'), findsOneWidget);
    expect(find.textContaining('支出'), findsWidgets);
    expect(find.textContaining('结余'), findsOneWidget);
    expect(find.byTooltip('更多功能'), findsOneWidget);
    await tester.tap(find.byTooltip('更多功能'));
    await tester.pumpAndSettle();
    expect(find.text('照片'), findsOneWidget);
    expect(find.text('拍摄'), findsOneWidget);
    expect(find.byIcon(Icons.photo_library_rounded), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
    final photoCenter = tester.getCenter(find.text('照片'));
    final cameraCenter = tester.getCenter(find.text('拍摄'));
    final composerWidth = tester.getSize(find.byType(ChatComposer)).width;
    expect(photoCenter.dx, lessThan(cameraCenter.dx));
    expect((photoCenter.dy - cameraCenter.dy).abs(), lessThan(1));
    expect(photoCenter.dx, closeTo(composerWidth / 8, 16));
    expect(cameraCenter.dx, closeTo(composerWidth * 3 / 8, 16));
    expect(
      cameraCenter.dx - photoCenter.dx,
      closeTo(composerWidth / 4, 16),
    );
    expect(find.text('添加账单图片'), findsNothing);
    await tester.tap(find.byTooltip('更多功能'));
    await tester.pumpAndSettle();
    expect(find.text('照片'), findsNothing);
    expect(find.text('拍摄'), findsNothing);
  });

  testWidgets('failed chat restores the unsent question', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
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
          modelChatClientProvider.overrideWithValue(_FailingChatClient()),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '这个月花了多少');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(find.text('聊天超时，请检查网络后重试'), findsOneWidget);
    expect(find.text('这个月花了多少'), findsWidgets);
    expect(find.text('小账'), findsWidgets);
  });

  testWidgets('turning off a skill hides it from the chat empty state', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final skills = InMemoryChatSkillStore();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
          chatSkillStoreProvider.overrideWithValue(skills),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('AI 技能'));
    await tester.pumpAndSettle();
    expect(find.text('打开后，聊天可以调用对应工具。查询结果仍由本机账本计算。'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('账本查询'), findsNothing);
    expect(find.text('文字记账'), findsOneWidget);
  });

  testWidgets('AI skills page lists the newly added skills', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('AI 技能'));
    await tester.pumpAndSettle();
    for (final name in ['周期账', '分类预算', '账单整理', '导入记录', '流水导出', '自动备份']) {
      await tester.scrollUntilVisible(find.text(name), 240);
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('chat history is restored after leaving the page', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final history = InMemoryChatHistoryStore();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(history),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '这个月花了多少');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('这是本月计算结果。'), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    expect(find.text('这个月花了多少'), findsWidgets);
    expect(find.text('这是本月计算结果。'), findsOneWidget);

    await tester.tap(find.byTooltip('清空聊天'));
    await tester.pumpAndSettle();
    expect(find.text('清空聊天记录？'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(find.text('小账'), findsWidgets);
    expect(await history.load(), isEmpty);
  });

  testWidgets('tapping a faq tag sends the question', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    expect(find.text('这个月花了多少'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '先记下草稿');
    await tester.tap(find.text('这个月花了多少'));
    await tester.pumpAndSettle();
    expect(find.text('这是本月计算结果。'), findsOneWidget);
    expect(find.textContaining('支出'), findsWidgets);
    expect(find.text('先记下草稿'), findsOneWidget);
  });

  testWidgets('faq maintenance can add and delete a question', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final faqs = InMemoryChatFaqStore();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(
            InMemoryChatHistoryStore(),
          ),
          chatFaqStoreProvider.overrideWithValue(faqs),
          assistantProfileStoreProvider.overrideWithValue(
            InMemoryAssistantProfileStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('常见问题'));
    await tester.pumpAndSettle();
    expect(find.text('常见问题'), findsOneWidget);
    await tester.tap(find.text('新增问题'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '今天花了多少');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect((await faqs.load()).any((item) => item.text == '今天花了多少'), isTrue);
    await tester.scrollUntilVisible(find.text('今天花了多少'), 200);
    expect(find.text('今天花了多少'), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(find.text('今天花了多少'), findsOneWidget);

    await tester.tap(find.byTooltip('常见问题'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('今天花了多少'), 200);
    final delete = find.descendant(
      of: find.ancestor(of: find.text('今天花了多少'), matching: find.byType(Row)),
      matching: find.byTooltip('删除常见问题'),
    );
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect((await faqs.load()).any((item) => item.text == '今天花了多少'), isFalse);
    expect(find.text('今天花了多少'), findsNothing);
  });

  testWidgets('assistant name can be customized from chat page', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final profile = InMemoryAssistantProfileStore();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(
            InMemoryChatHistoryStore(),
          ),
          chatFaqStoreProvider.overrideWithValue(InMemoryChatFaqStore()),
          assistantProfileStoreProvider.overrideWithValue(profile),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.text('小账')));
    await tester.pumpAndSettle();
    expect(find.text('助手资料'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '账账');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect((await profile.load()).name, '账账');
    expect(find.text('账账'), findsWidgets);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('账账'), findsOneWidget);
  });

  testWidgets('latest chat message stays above the frosted composer', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final history = InMemoryChatHistoryStore();
    await history.save([
      for (var i = 1; i <= 8; i++) ...[
        ChatMessage(role: ChatRole.user, content: '问题$i'),
        ChatMessage(role: ChatRole.assistant, content: '这是第$i条回复，用来把聊天记录撑满屏幕。'),
      ],
      const ChatMessage(role: ChatRole.assistant, content: '最后一条完整可见的回复'),
    ]);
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(history),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();

    final lastMessage = tester.getRect(find.text('最后一条完整可见的回复'));
    final faqTag = tester.getRect(find.text('这个月花了多少'));
    expect(lastMessage.bottom, lessThanOrEqualTo(faqTag.top));
  });

  testWidgets('scrolling chat dismisses the focused input', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final history = InMemoryChatHistoryStore();
    await history.save([
      for (var i = 1; i <= 8; i++) ...[
        ChatMessage(role: ChatRole.user, content: '问题$i'),
        ChatMessage(role: ChatRole.assistant, content: '这是第$i条回复，用来把聊天记录撑满屏幕。'),
      ],
      const ChatMessage(role: ChatRole.assistant, content: '最后一条完整可见的回复'),
    ]);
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
          chatSkillStoreProvider.overrideWithValue(InMemoryChatSkillStore()),
          chatHistoryStoreProvider.overrideWithValue(history),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );

    await tester.drag(find.text('最后一条完整可见的回复'), const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isFalse,
    );
  });

  testWidgets('chat input stays a normal text field without voice hold', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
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
          modelChatClientProvider.overrideWithValue(_FakeChatClient()),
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
    await tester.tap(find.byTooltip('小账'));
    await tester.pumpAndSettle();
    expect(find.text('查账、记账，或描述这一笔'), findsOneWidget);
    expect(find.text('可按住 转文字'), findsNothing);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(TextField)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('正在听，松开结束'), findsNothing);
    await gesture.up();
    await tester.pump();
  });
}
