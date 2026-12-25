import 'dart:io';

import 'package:bookkeeping/application/capture/capture_commands.dart';
import 'package:bookkeeping/application/chat/assistant_profile_commands.dart';
import 'package:bookkeeping/application/chat/chat_commands.dart';
import 'package:bookkeeping/application/chat/chat_faq_commands.dart';
import 'package:bookkeeping/application/chat/chat_pending_executor.dart';
import 'package:bookkeeping/application/chat/ledger_chat_analysis.dart';
import 'package:bookkeeping/application/chat/ledger_chat_query.dart';
import 'package:bookkeeping/application/chat/skills/account_skill.dart';
import 'package:bookkeeping/application/chat/skills/analysis_skill.dart';
import 'package:bookkeeping/application/chat/skills/annual_bill_skill.dart';
import 'package:bookkeeping/application/chat/skills/assistant_skill.dart';
import 'package:bookkeeping/application/chat/skills/asset_skill.dart';
import 'package:bookkeeping/application/chat/skills/budget_skill.dart';
import 'package:bookkeeping/application/chat/skills/catalog_skill.dart';
import 'package:bookkeeping/application/chat/skills/chat_skill_registry.dart';
import 'package:bookkeeping/application/chat/skills/faq_skill.dart';
import 'package:bookkeeping/application/chat/skills/image_record_skill.dart';
import 'package:bookkeeping/application/chat/skills/inbox_skill.dart';
import 'package:bookkeeping/application/chat/skills/ledger_query_skill.dart';
import 'package:bookkeeping/application/chat/skills/ledger_record_skill.dart';
import 'package:bookkeeping/application/ledger/account_commands.dart';
import 'package:bookkeeping/application/ledger/category_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/error/app_failure.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/capture_draft.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/ports/capture_file_store.dart';
import 'package:bookkeeping/domain/capture/ports/text_recognizer.dart';
import 'package:bookkeeping/domain/chat/entities/chat_completion.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_tool.dart';
import 'package:bookkeeping/domain/chat/entities/chat_turn.dart';
import 'package:bookkeeping/domain/chat/ports/model_chat_client.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/chat/entities/assistant_profile.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeChatClient implements ModelChatClient {
  _FakeChatClient(this.reply);

  final String reply;
  List<ChatMessage> lastMessages = const [];
  List<ChatToolSpec> lastTools = const [];

  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    lastMessages = messages;
    lastTools = tools;
    return Success(ChatCompletion(content: reply));
  }
}

class _FailingAfterToolsClient implements ModelChatClient {
  _FailingAfterToolsClient(this.first);

  final ChatCompletion first;
  var calls = 0;

  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    calls += 1;
    if (calls == 1) {
      return Success(first);
    }
    return const Failure(AppFailure(FailureCode.modelFailed, '聊天超时，请检查网络后重试'));
  }
}

class _ScriptedChatClient implements ModelChatClient {
  _ScriptedChatClient(this.script);

  final List<ChatCompletion> script;
  final requests = <({List<ChatMessage> messages, List<ChatToolSpec> tools})>[];
  var index = 0;

  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    requests.add((messages: messages, tools: tools));
    final completion = script[index];
    index += 1;
    return Success(completion);
  }
}

class _FakeRecognizer implements TextRecognizer {
  @override
  Future<Result<RecognizedText>> recognize(String imagePath) async {
    return const Success(
      RecognizedText(
        fullText: '微信支付\n支付成功\n瑞幸咖啡\n¥28.00',
        lines: ['微信支付', '支付成功', '瑞幸咖啡', '¥28.00'],
      ),
    );
  }
}

class _FakeFileStore implements CaptureFileStore {
  @override
  Future<String> persistTempCopy(String sourcePath) async => sourcePath;

  @override
  Future<void> deleteIfExists(String path) async {}
}

const _ready = ModelSettings(
  enabled: true,
  baseUrl: 'https://example.com/v1',
  apiKey: 'test-key',
  model: 'demo-model',
);

ChatSkillRegistry _registry(
  InMemoryLedgerRepository repo,
  Clock clock, {
  InMemoryBudgetStore? budgetStore,
  InMemoryChatFaqStore? faqStore,
  InMemoryAssistantProfileStore? profileStore,
}) {
  final query = LedgerChatQuery(repo, clock);
  final analysis = LedgerChatAnalysis(repo, clock);
  final faqs = faqStore ?? InMemoryChatFaqStore();
  final profile = profileStore ?? InMemoryAssistantProfileStore();
  return ChatSkillRegistry([
    LedgerQuerySkill(query),
    LedgerRecordSkill(
      repository: repo,
      addManualEntry: AddManualEntry(repo, clock),
      updateTransaction: UpdateTransaction(repo, clock),
      clock: clock,
      query: query,
    ),
    AssetSkill(repository: repo),
    AccountSkill(
      repository: repo,
      saveAccount: SaveAccount(repo),
      reorderAccounts: ReorderAccounts(repo),
    ),
    BudgetSkill(
      repository: repo,
      budgetStore: budgetStore ?? InMemoryBudgetStore(),
      clock: clock,
    ),
    CatalogSkill(
      repository: repo,
      saveCategory: SaveCategory(repo),
      reorderCategories: ReorderCategories(repo),
    ),
    AnalysisSkill(analysis),
    AnnualBillSkill(analysis),
    InboxSkill(
      repository: repo,
      confirmDraft: ConfirmDraft(repo, clock),
      updateDraft: UpdateDraft(repo),
      clock: clock,
    ),
    ImageRecordSkill(),
    FaqSkill(
      store: faqs,
      saveFaq: SaveChatFaq(faqs),
      reorderFaqs: ReorderChatFaqs(faqs),
    ),
    AssistantSkill(
      store: profile,
      saveName: SaveAssistantName(profile),
    ),
  ]);
}

ChatWithLedger _chat({
  required InMemoryLedgerRepository repo,
  required ModelChatClient client,
  InMemoryModelSettingsStore? settings,
  InMemoryChatSkillStore? skills,
  InMemoryBudgetStore? budgetStore,
  InMemoryAssistantProfileStore? profileStore,
  InMemoryChatFaqStore? faqStore,
}) {
  final clock = FixedClock(DateTime(2026, 12, 23, 12));
  final faqs = faqStore ?? InMemoryChatFaqStore();
  final profile = profileStore ?? InMemoryAssistantProfileStore();
  return ChatWithLedger(
    repository: repo,
    settingsStore: settings ?? InMemoryModelSettingsStore(_ready),
    chatClient: client,
    registry: _registry(
      repo,
      clock,
      budgetStore: budgetStore,
      faqStore: faqs,
      profileStore: profile,
    ),
    skillStore: skills ?? InMemoryChatSkillStore(),
    ingestCapture: IngestCapture(
      repository: repo,
      recognizer: _FakeRecognizer(),
      fileStore: _FakeFileStore(),
      clock: clock,
    ),
    profileStore: profile,
    pendingExecutor: ChatPendingExecutor(
      repository: repo,
      deleteTransaction: DeleteTransaction(repo),
      discardDraft: DiscardDraft(repo),
      deleteCategory: DeleteCategory(repo),
      deleteAccount: DeleteAccount(repo),
      budgetStore: budgetStore ?? InMemoryBudgetStore(),
      clock: clock,
      deleteFaq: DeleteChatFaq(faqs),
      resetFaqs: ResetChatFaqs(faqs),
      resetAssistantName: ResetAssistantName(profile),
    ),
    clock: clock,
  );
}

void main() {
  test('chat stays closed until model recognition is ready', () async {
    final chat = _chat(
      repo: InMemoryLedgerRepository(),
      client: _FakeChatClient('{}'),
      settings: InMemoryModelSettingsStore(),
    );

    final result = await chat.call(history: const [], question: '这个月花了多少');
    expect(result.isFailure, isTrue);
    expect(result.failure.message, '请先开启并配置模型识别');
  });

  test('query intent returns locally calculated ledger totals', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-1',
        type: TransactionType.expense,
        amount: const Money.fromFen(1850),
        occurredAt: DateTime(2026, 12, 22, 19),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-1',
        createdAt: DateTime(2026, 12, 22, 19),
        updatedAt: DateTime(2026, 12, 22, 19),
      ),
    );
    final client = _FakeChatClient(
      '{"intent":"query","reply":"这是本月餐饮支出。","query":{"period":"month","type":"expense","category":"餐饮"}}',
    );
    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '这个月餐饮花了多少');

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.query?.expense.fen, 1850);
    expect(result.requireValue.query?.categories.single.categoryName, '餐饮');
    expect(client.lastMessages.first.content, contains('可用分类'));
    expect(client.lastMessages.first.content, contains('个人记账助手「小账」'));
    expect(client.lastTools.map((item) => item.name), contains('query_ledger'));
  });

  test('system prompt uses the custom assistant name', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FakeChatClient('{"intent":"chat","reply":"你好。"}');
    final result = await _chat(
      repo: repo,
      client: client,
      profileStore: InMemoryAssistantProfileStore(
        const AssistantProfile(name: '账账'),
      ),
    ).call(history: const [], question: '你好');

    expect(result.isSuccess, isTrue);
    expect(client.lastMessages.first.content, contains('个人记账助手「账账」'));
  });

  test('record intent writes a ledger transaction from chat', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FakeChatClient(
      '{"intent":"record","reply":"已帮你记下午饭。","record":{"type":"expense","amountYuan":"28.00","merchant":"瑞幸咖啡","category":"餐饮","account":"微信"}}',
    );

    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '午饭瑞幸花了28，微信付的');

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.recorded?.amount.fen, 2800);
    expect(result.requireValue.recorded?.merchant, '瑞幸咖啡');
    expect((await repo.listTransactions()).length, 1);
  });

  test('tool call query uses local ledger totals then answers', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-1',
        type: TransactionType.expense,
        amount: const Money.fromFen(1850),
        occurredAt: DateTime(2026, 12, 22, 19),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-1',
        createdAt: DateTime(2026, 12, 22, 19),
        updatedAt: DateTime(2026, 12, 22, 19),
      ),
    );
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'query_ledger',
            arguments: '{"period":"month","type":"expense","category":"餐饮"}',
          ),
        ],
      ),
      const ChatCompletion(content: '这个月餐饮花了 18.50 元。'),
    ]);

    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '这个月餐饮花了多少');

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.reply, '这个月餐饮花了 18.50 元。');
    expect(result.requireValue.query?.expense.fen, 1850);
    expect(result.requireValue.usedTools, ['query_ledger']);
    expect(client.requests, hasLength(2));
    expect(client.requests.last.messages.last.role, ChatRole.tool);
    expect(client.requests.last.messages.last.content, contains('18.50'));
  });

  test('chat sends only the latest bounded history to the model', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FakeChatClient('先聊聊别的。');
    await _chat(repo: repo, client: client).call(
      history: [
        for (var i = 0; i < 24; i++)
          ChatMessage(role: ChatRole.user, content: '旧问题$i'),
      ],
      question: '现在呢',
    );

    final contents = client.lastMessages.map((item) => item.content).toList();
    expect(contents, isNot(contains('旧问题0')));
    expect(contents, contains('旧问题8'));
    expect(contents, contains('旧问题23'));
    expect(contents.last, '现在呢');
    expect(
      client.lastMessages.where((item) => item.role != ChatRole.system),
      hasLength(17),
    );
  });

  test('disabled skill is not offered to the model', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FakeChatClient('先聊聊别的。');
    await _chat(
      repo: repo,
      client: client,
      skills: InMemoryChatSkillStore({'ledger_query'}),
    ).call(history: const [], question: '你好');

    expect(
      client.lastTools.map((item) => item.name),
      isNot(contains('query_ledger')),
    );
    expect(client.lastTools.map((item) => item.name), contains('record_entry'));
  });

  test('image chat uses screenshot recognition to post a bill', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final file = File('${Directory.systemTemp.path}/chat-bill-test.png');
    await file.writeAsBytes(const [1, 2, 3, 4]);
    addTearDown(() async {
      if (await file.exists()) await file.delete();
    });

    final result = await _chat(
      repo: repo,
      client: _FakeChatClient('unused'),
    ).call(history: const [], question: '', imagePath: file.path);

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.recorded?.amount.fen, 2800);
    expect(result.requireValue.recorded?.merchant, '瑞幸咖啡');
    expect(result.requireValue.recorded?.source, EntrySource.screenshot);
  });

  test('camera image chat posts with camera source', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final file = File('${Directory.systemTemp.path}/chat-camera-bill-test.jpg');
    await file.writeAsBytes(const [1, 2, 3, 4]);
    addTearDown(() async {
      if (await file.exists()) await file.delete();
    });

    final result = await _chat(repo: repo, client: _FakeChatClient('unused'))
        .call(
          history: const [],
          question: '',
          imagePath: file.path,
          imageSource: CaptureSourceType.camera,
        );

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.recorded?.source, EntrySource.camera);
    expect(result.requireValue.recorded?.note, '来自拍照识别');
  });

  test('empty camera image chat fails with photo wording', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final file = File(
      '${Directory.systemTemp.path}/chat-camera-empty-test.jpg',
    );
    await file.writeAsBytes(const []);
    addTearDown(() async {
      if (await file.exists()) await file.delete();
    });

    final result = await _chat(repo: repo, client: _FakeChatClient('unused'))
        .call(
          history: const [],
          question: '',
          imagePath: file.path,
          imageSource: CaptureSourceType.camera,
        );

    expect(result.isSuccess, isFalse);
    expect(result.failure.message, '照片读取失败');
  });

  test('record tool accepts numeric amount and writes local ledger', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'record_entry',
            arguments:
                '{"type":"expense","amountYuan":28.5,"merchant":"瑞幸咖啡","category":"餐饮","account":"微信"}',
          ),
        ],
      ),
      const ChatCompletion(content: '已记入瑞幸咖啡。'),
    ]);

    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '午饭瑞幸 28.5');

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.recorded?.amount.fen, 2850);
    expect(result.requireValue.recordAction, ChatRecordAction.created);
    expect((await repo.listTransactions()).single.merchant, '瑞幸咖啡');
  });

  test('find update and delete tools change the same bill', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-1',
        type: TransactionType.expense,
        amount: const Money.fromFen(1850),
        occurredAt: DateTime(2026, 12, 22, 19),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-1',
        createdAt: DateTime(2026, 12, 22, 19),
        updatedAt: DateTime(2026, 12, 22, 19),
      ),
    );
    final updateClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'find_transactions',
            arguments: '{"merchant":"面馆","amountYuan":"18.50"}',
          ),
        ],
      ),
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-2',
            name: 'update_entry',
            arguments: '{"id":"tx-1","amountYuan":"20.00","merchant":"面馆"}',
          ),
        ],
      ),
      const ChatCompletion(content: '已把面馆改成 20 元。'),
    ]);

    final updated = await _chat(
      repo: repo,
      client: updateClient,
    ).call(history: const [], question: '把面馆改成20');
    expect(updated.requireValue.recorded?.amount.fen, 2000);
    expect(updated.requireValue.recordAction, ChatRecordAction.updated);

    final deleteClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-3',
            name: 'delete_entry',
            arguments: '{"id":"tx-1"}',
          ),
        ],
      ),
      const ChatCompletion(content: '已删除面馆这笔。'),
    ]);
    final chat = _chat(repo: repo, client: deleteClient);
    final deleted = await chat.call(history: const [], question: '删除面馆那笔');
    expect(deleted.requireValue.pending?.kind, ChatPendingKind.deleteEntry);
    expect(deleted.requireValue.mutatedLedger, isFalse);
    expect(await repo.listTransactions(), hasLength(1));

    final confirmed = await chat.confirmPending(deleted.requireValue.pending!);
    expect(confirmed.requireValue.recordAction, ChatRecordAction.deleted);
    expect(await repo.listTransactions(), isEmpty);
  });

  test('assets and budget tools return locally calculated numbers', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-1',
        type: TransactionType.expense,
        amount: const Money.fromFen(1850),
        occurredAt: DateTime(2026, 12, 22, 19),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-1',
        createdAt: DateTime(2026, 12, 22, 19),
        updatedAt: DateTime(2026, 12, 22, 19),
      ),
    );
    final budgetStore = InMemoryBudgetStore();
    await budgetStore.saveMonthlyFen(180000);
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(id: 'call-1', name: 'query_assets', arguments: '{}'),
          ChatToolCall(id: 'call-2', name: 'query_budget', arguments: '{}'),
        ],
      ),
      const ChatCompletion(content: '资产和预算都查好了。'),
    ]);

    final result = await _chat(
      repo: repo,
      client: client,
      budgetStore: budgetStore,
    ).call(history: const [], question: '资产和预算怎么样');

    expect(result.requireValue.assets?.total.fen, -1850);
    expect(result.requireValue.budget?.budget.fen, 180000);
    expect(result.requireValue.budget?.spent.fen, 1850);
    expect(result.requireValue.budget?.remaining.fen, 178150);
  });

  test('executes every tool call in the same round', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(id: 'c1', name: 'list_accounts', arguments: '{}'),
          ChatToolCall(id: 'c2', name: 'list_categories', arguments: '{}'),
          ChatToolCall(id: 'c3', name: 'query_assets', arguments: '{}'),
          ChatToolCall(id: 'c4', name: 'query_budget', arguments: '{}'),
          ChatToolCall(id: 'c5', name: 'list_pending_drafts', arguments: '{}'),
        ],
      ),
      const ChatCompletion(content: '都查完了。'),
    ]);

    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '把支付方式分类资产预算待确认都看一下');

    expect(result.requireValue.usedTools, [
      'list_accounts',
      'list_categories',
      'query_assets',
      'query_budget',
      'list_pending_drafts',
    ]);
    expect(
      client.requests.last.messages.where((item) => item.role == ChatRole.tool),
      hasLength(5),
    );
  });

  test('keeps local tool results when the follow-up model call fails', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FailingAfterToolsClient(
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'record_entry',
            arguments:
                '{"amountYuan":"12.00","merchant":"地铁","category":"交通","account":"微信"}',
          ),
        ],
      ),
    );

    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '地铁12元');

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.recorded?.merchant, '地铁');
    expect(result.requireValue.mutatedLedger, isTrue);
    expect(result.requireValue.reply, contains('超时'));
    expect((await repo.listTransactions()), hasLength(1));
  });

  test('disabled image skill rejects screenshot bookkeeping', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final file = File('${Directory.systemTemp.path}/chat-bill-disabled.png');
    await file.writeAsBytes(const [1, 2, 3, 4]);
    addTearDown(() async {
      if (await file.exists()) await file.delete();
    });

    final result = await _chat(
      repo: repo,
      client: _FakeChatClient('unused'),
      skills: InMemoryChatSkillStore({'image_record'}),
    ).call(history: const [], question: '', imagePath: file.path);

    expect(result.isFailure, isTrue);
    expect(result.failure.message, '图片记账技能已关闭');
    expect(await repo.listTransactions(), isEmpty);
  });

  test('disabled query skill ignores legacy query json', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FakeChatClient(
      '{"intent":"query","reply":"我不能查账。","query":{"period":"month"}}',
    );
    final result = await _chat(
      repo: repo,
      client: client,
      skills: InMemoryChatSkillStore({'ledger_query'}),
    ).call(history: const [], question: '这个月花了多少');

    expect(result.requireValue.query, isNull);
    expect(result.requireValue.reply, '我不能查账。');
  });

  test('strips markdown markers from the assistant reply', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(id: 'call-1', name: 'query_budget', arguments: '{}'),
        ],
      ),
      const ChatCompletion(content: '还剩 **¥1781.50**。'),
    ]);

    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '预算还剩多少');

    expect(result.requireValue.reply, '还剩 ¥1781.50。');
  });

  test(
    'strips markdown lists and internal ledger notes from the reply',
    () async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      final client = _FakeChatClient('对比结果：\n- 12月支出：¥18.50\n本地预算：预算 ¥1800.00');
      final result = await _chat(
        repo: repo,
        client: client,
      ).call(history: const [], question: '对比一下');

      expect(result.requireValue.reply, '对比结果：\n12月支出：¥18.50');
    },
  );

  test('does not trust a write claim when no tool actually wrote', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FakeChatClient('已新增支付方式：TestAcc。');
    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: 'Add an account named TestAcc');

    expect(result.requireValue.reply, '这次没有真正写入账本。请再说一次要做的操作。');
    expect(
      (await repo.listAccounts()).any((item) => item.name == 'TestAcc'),
      isFalse,
    );
  });

  test('adding an existing category reuses the current one', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final before = (await repo.listCategories()).length;
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'add_category',
            arguments: '{"name":"交通","type":"expense"}',
          ),
        ],
      ),
      const ChatCompletion(content: '交通分类已经有了。'),
    ]);

    final result = await _chat(
      repo: repo,
      client: client,
    ).call(history: const [], question: '新增交通分类');

    expect(result.requireValue.mutatedLedger, isFalse);
    expect((await repo.listCategories()).length, before);
    expect(client.requests.last.messages.last.content, contains('existed'));
  });

  test(
    'compare ledger uses local totals for this month and last month',
    () async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await repo.saveTransaction(
        LedgerTransaction(
          id: 'tx-now',
          type: TransactionType.expense,
          amount: const Money.fromFen(3000),
          occurredAt: DateTime(2026, 12, 10, 12),
          accountId: 'wechat',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          source: EntrySource.manual,
          fingerprint: 'tx-now',
          createdAt: DateTime(2026, 12, 10, 12),
          updatedAt: DateTime(2026, 12, 10, 12),
        ),
      );
      await repo.saveTransaction(
        LedgerTransaction(
          id: 'tx-prev',
          type: TransactionType.expense,
          amount: const Money.fromFen(1200),
          occurredAt: DateTime(2026, 11, 8, 12),
          accountId: 'wechat',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          source: EntrySource.manual,
          fingerprint: 'tx-prev',
          createdAt: DateTime(2026, 11, 8, 12),
          updatedAt: DateTime(2026, 11, 8, 12),
        ),
      );
      final client = _ScriptedChatClient([
        const ChatCompletion(
          content: '',
          toolCalls: [
            ChatToolCall(
              id: 'call-1',
              name: 'compare_ledger',
              arguments: '{"period":"month"}',
            ),
          ],
        ),
        const ChatCompletion(content: '这个月比上个月多花了。'),
      ]);

      final result = await _chat(
        repo: repo,
        client: client,
      ).call(history: const [], question: '这个月比上个月花得多吗');

      expect(result.requireValue.compare?.currentExpense.fen, 3000);
      expect(result.requireValue.compare?.previousExpense.fen, 1200);
      expect(result.requireValue.compare?.expenseDelta.fen, 1800);
      expect(client.requests.last.messages.last.content, contains('30.00'));
    },
  );

  test('set budget waits for confirmation before writing', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final budgetStore = InMemoryBudgetStore();
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'set_budget',
            arguments: '{"amountYuan":"2000"}',
          ),
        ],
      ),
      const ChatCompletion(content: '请确认是否把预算改成 2000 元。'),
    ]);
    final chat = _chat(repo: repo, client: client, budgetStore: budgetStore);
    final asked = await chat.call(history: const [], question: '把预算改成2000');

    expect(asked.requireValue.pending?.kind, ChatPendingKind.setBudget);
    expect(await budgetStore.loadMonthlyFen(), 0);

    final confirmed = await chat.confirmPending(asked.requireValue.pending!);
    expect(confirmed.requireValue.budget?.budget.fen, 200000);
    expect(await budgetStore.loadMonthlyFen(), 200000);
  });

  test('inbox tools can update confirm and discard a draft', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveDraft(
      CaptureDraft(
        id: 'draft-1',
        type: TransactionType.expense,
        amount: const Money.fromFen(2800),
        occurredAt: DateTime(2026, 12, 22, 12),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '瑞幸咖啡',
        note: '',
        source: EntrySource.screenshot,
        fingerprint: 'draft-1',
        rawText: '瑞幸',
        reason: '金额待确认',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 22, 12),
      ),
    );
    final updateClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'update_draft',
            arguments:
                '{"id":"draft-1","amountYuan":"30.00","merchant":"瑞幸咖啡"}',
          ),
        ],
      ),
      const ChatCompletion(content: '草稿已改成 30 元。'),
    ]);
    final updated = await _chat(
      repo: repo,
      client: updateClient,
    ).call(history: const [], question: '把瑞幸草稿改成30');
    expect(updated.requireValue.draft?.amount.fen, 3000);

    final confirmClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-2',
            name: 'confirm_draft',
            arguments: '{"id":"draft-1"}',
          ),
        ],
      ),
      const ChatCompletion(content: '已确认入账。'),
    ]);
    final confirmed = await _chat(
      repo: repo,
      client: confirmClient,
    ).call(history: const [], question: '确认入账');
    expect(confirmed.requireValue.recorded?.amount.fen, 3000);
    expect(await repo.listPendingDrafts(), isEmpty);
    expect(await repo.listTransactions(), hasLength(1));

    await repo.saveDraft(
      CaptureDraft(
        id: 'draft-2',
        type: TransactionType.expense,
        amount: const Money.fromFen(900),
        occurredAt: DateTime(2026, 12, 22, 18),
        accountId: 'wechat',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        source: EntrySource.screenshot,
        fingerprint: 'draft-2',
        rawText: '地铁',
        reason: '待确认',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 22, 18),
      ),
    );
    final discardClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-3',
            name: 'discard_draft',
            arguments: '{"id":"draft-2"}',
          ),
        ],
      ),
      const ChatCompletion(content: '请确认是否丢弃地铁草稿。'),
    ]);
    final chat = _chat(repo: repo, client: discardClient);
    final asked = await chat.call(history: const [], question: '丢掉地铁草稿');
    expect(asked.requireValue.pending?.kind, ChatPendingKind.discardDraft);
    expect(await repo.listPendingDrafts(), hasLength(1));
    await chat.confirmPending(asked.requireValue.pending!);
    expect(await repo.listPendingDrafts(), isEmpty);
  });

  test(
    'rename category writes immediately and delete waits for confirmation',
    () async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      final renameClient = _ScriptedChatClient([
        const ChatCompletion(
          content: '',
          toolCalls: [
            ChatToolCall(
              id: 'call-1',
              name: 'rename_category',
              arguments: '{"name":"交通","newName":"出行","type":"expense"}',
            ),
          ],
        ),
        const ChatCompletion(content: '交通已改成出行。'),
      ]);
      final renamed = await _chat(
        repo: repo,
        client: renameClient,
      ).call(history: const [], question: '把交通改成出行');
      expect(renamed.requireValue.mutatedLedger, isTrue);
      expect(
        (await repo.listCategories()).any((item) => item.name == '出行'),
        isTrue,
      );

      final deleteClient = _ScriptedChatClient([
        const ChatCompletion(
          content: '',
          toolCalls: [
            ChatToolCall(
              id: 'call-2',
              name: 'delete_category',
              arguments: '{"name":"出行","type":"expense"}',
            ),
          ],
        ),
        const ChatCompletion(content: '请确认是否删除出行分类。'),
      ]);
      final chat = _chat(repo: repo, client: deleteClient);
      final asked = await chat.call(history: const [], question: '删除出行分类');
      expect(asked.requireValue.pending?.kind, ChatPendingKind.deleteCategory);
      expect(
        (await repo.listCategories()).any((item) => item.name == '出行'),
        isTrue,
      );
      await chat.confirmPending(asked.requireValue.pending!);
      expect(
        (await repo.listCategories()).any((item) => item.name == '出行'),
        isFalse,
      );
    },
  );

  test('year trend and category share use local ledger totals', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-dec-food',
        type: TransactionType.expense,
        amount: const Money.fromFen(3000),
        occurredAt: DateTime(2026, 12, 10, 12),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-dec-food',
        createdAt: DateTime(2026, 12, 10, 12),
        updatedAt: DateTime(2026, 12, 10, 12),
      ),
    );
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-dec-refund',
        type: TransactionType.refund,
        amount: const Money.fromFen(500),
        occurredAt: DateTime(2026, 12, 11, 12),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-dec-refund',
        createdAt: DateTime(2026, 12, 11, 12),
        updatedAt: DateTime(2026, 12, 11, 12),
      ),
    );
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-nov',
        type: TransactionType.expense,
        amount: const Money.fromFen(1200),
        occurredAt: DateTime(2026, 11, 8, 12),
        accountId: 'wechat',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-nov',
        createdAt: DateTime(2026, 11, 8, 12),
        updatedAt: DateTime(2026, 11, 8, 12),
      ),
    );
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-income',
        type: TransactionType.income,
        amount: const Money.fromFen(8000),
        occurredAt: DateTime(2026, 12, 5, 12),
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-income',
        createdAt: DateTime(2026, 12, 5, 12),
        updatedAt: DateTime(2026, 12, 5, 12),
      ),
    );

    final trendClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(id: 'call-1', name: 'query_year_trend', arguments: '{"year":2026}'),
        ],
      ),
      const ChatCompletion(content: '今年趋势已经算好了。'),
    ]);
    final trend = await _chat(repo: repo, client: trendClient).call(
      history: const [],
      question: '看看今年每月花销',
    );
    expect(trend.requireValue.analysis?.title, '2026年趋势');
    expect(trend.requireValue.analysis?.trend, hasLength(12));
    expect(trend.requireValue.analysis?.trend[10].expense.fen, 1200);
    expect(trend.requireValue.analysis?.trend[11].expense.fen, 2500);
    expect(trend.requireValue.analysis?.trend[11].income.fen, 8000);

    final shareClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-2',
            name: 'query_category_share',
            arguments: '{"period":"month","month":"2026-12"}',
          ),
        ],
      ),
      const ChatCompletion(content: '这个月餐饮占比最高。'),
    ]);
    final share = await _chat(repo: repo, client: shareClient).call(
      history: const [],
      question: '这个月分类占比',
    );
    expect(share.requireValue.analysis?.title, '2026年12月支出分类占比');
    expect(share.requireValue.analysis?.total.fen, 2500);
    expect(share.requireValue.analysis?.shares.single.categoryName, '餐饮');
    expect(share.requireValue.analysis?.shares.single.percent, '100.0%');
  });

  test('annual bills summarize year and monthly totals locally', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-year-expense',
        type: TransactionType.expense,
        amount: const Money.fromFen(3000),
        occurredAt: DateTime(2026, 12, 10, 12),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-year-expense',
        createdAt: DateTime(2026, 12, 10, 12),
        updatedAt: DateTime(2026, 12, 10, 12),
      ),
    );
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-year-income',
        type: TransactionType.income,
        amount: const Money.fromFen(8000),
        occurredAt: DateTime(2026, 12, 5, 12),
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-year-income',
        createdAt: DateTime(2026, 12, 5, 12),
        updatedAt: DateTime(2026, 12, 5, 12),
      ),
    );
    final client = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(id: 'call-1', name: 'query_annual_bills', arguments: '{"year":2026}'),
        ],
      ),
      const ChatCompletion(content: '今年账单已经汇总。'),
    ]);

    final result = await _chat(repo: repo, client: client).call(
      history: const [],
      question: '今年账单怎么样',
    );

    expect(result.requireValue.annualBill?.year, 2026);
    expect(result.requireValue.annualBill?.income.fen, 8000);
    expect(result.requireValue.annualBill?.expense.fen, 3000);
    expect(result.requireValue.annualBill?.balance.fen, 5000);
    expect(result.requireValue.annualBill?.months.last.month, 12);
    expect(result.requireValue.annualBill?.months.last.expense.fen, 3000);
  });

  test('reorders categories and payment methods from chat tools', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final categoryClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-1',
            name: 'reorder_categories',
            arguments: '{"type":"expense","name":"交通","position":1}',
          ),
        ],
      ),
      const ChatCompletion(content: '交通已经排到最前面。'),
    ]);
    final categories = await _chat(repo: repo, client: categoryClient).call(
      history: const [],
      question: '把交通分类排到第一',
    );
    expect(categories.requireValue.mutatedLedger, isTrue);
    final expense = [
      for (final item in await repo.listCategories())
        if (item.type == TransactionType.expense) item,
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    expect(expense.first.name, '交通');

    final accountClient = _ScriptedChatClient([
      const ChatCompletion(
        content: '',
        toolCalls: [
          ChatToolCall(
            id: 'call-2',
            name: 'reorder_accounts',
            arguments: '{"names":"现金,微信,支付宝,银行卡"}',
          ),
        ],
      ),
      const ChatCompletion(content: '支付方式顺序已经调整。'),
    ]);
    final accounts = await _chat(repo: repo, client: accountClient).call(
      history: const [],
      question: '把现金排到支付方式第一',
    );
    expect(accounts.requireValue.mutatedLedger, isTrue);
    expect((await repo.listAccounts()).first.name, '现金');
  });

  test('disabled analysis skill is not offered to the model', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final client = _FakeChatClient('先聊聊别的。');
    await _chat(
      repo: repo,
      client: client,
      skills: InMemoryChatSkillStore({'analysis'}),
    ).call(history: const [], question: '你好');

    expect(client.lastTools.map((item) => item.name), isNot(contains('query_year_trend')));
    expect(client.lastTools.map((item) => item.name), contains('query_annual_bills'));
    expect(client.lastTools.map((item) => item.name), contains('reorder_accounts'));
  });
}
