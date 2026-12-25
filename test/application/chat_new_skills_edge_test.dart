import 'dart:io';

import 'package:bookkeeping/app/theme/category_icon_catalog.dart';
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
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/ports/capture_file_store.dart';
import 'package:bookkeeping/domain/capture/ports/text_recognizer.dart';
import 'package:bookkeeping/domain/chat/entities/assistant_profile.dart';
import 'package:bookkeeping/domain/chat/entities/chat_action.dart';
import 'package:bookkeeping/domain/chat/entities/chat_completion.dart';
import 'package:bookkeeping/domain/chat/entities/chat_faq.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_tool.dart';
import 'package:bookkeeping/domain/chat/ports/model_chat_client.dart';
import 'package:bookkeeping/domain/ledger/category_icon_keys.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedChatClient implements ModelChatClient {
  _ScriptedChatClient(this.script);

  final List<ChatCompletion> script;
  var index = 0;
  List<ChatToolSpec> lastTools = const [];

  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    lastTools = tools;
    final completion = script[index];
    index += 1;
    return Success(completion);
  }
}

class _PathRecognizer implements TextRecognizer {
  @override
  Future<Result<RecognizedText>> recognize(String imagePath) async {
    final amount = imagePath.contains('bill-b') ? '16.00' : '28.00';
    final merchant = imagePath.contains('bill-b') ? '全家便利店' : '瑞幸咖啡';
    return Success(
      RecognizedText(
        fullText: '微信支付\n支付成功\n$merchant\n¥$amount',
        lines: ['微信支付', '支付成功', merchant, '¥$amount'],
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

final _clock = FixedClock(DateTime(2026, 12, 23, 12));

class _Harness {
  _Harness({
    required this.repo,
    required this.faqs,
    required this.profile,
    required this.registry,
  });

  final InMemoryLedgerRepository repo;
  final InMemoryChatFaqStore faqs;
  final InMemoryAssistantProfileStore profile;
  final ChatSkillRegistry registry;

  ChatWithLedger chat(ModelChatClient client, {InMemoryChatSkillStore? skills}) {
    return ChatWithLedger(
      repository: repo,
      settingsStore: InMemoryModelSettingsStore(_ready),
      chatClient: client,
      registry: registry,
      skillStore: skills ?? InMemoryChatSkillStore(),
      ingestCapture: IngestCapture(
        repository: repo,
        recognizer: _PathRecognizer(),
        fileStore: _FakeFileStore(),
        clock: _clock,
      ),
      profileStore: profile,
      pendingExecutor: ChatPendingExecutor(
        repository: repo,
        deleteTransaction: DeleteTransaction(repo),
        discardDraft: DiscardDraft(repo),
        deleteCategory: DeleteCategory(repo),
        deleteAccount: DeleteAccount(repo),
        budgetStore: InMemoryBudgetStore(),
        clock: _clock,
        deleteFaq: DeleteChatFaq(faqs),
        resetFaqs: ResetChatFaqs(faqs),
        resetAssistantName: ResetAssistantName(profile),
      ),
      clock: _clock,
    );
  }
}

Future<_Harness> _harness() async {
  final repo = InMemoryLedgerRepository();
  await repo.ensureSeeded();
  final faqs = InMemoryChatFaqStore();
  final profile = InMemoryAssistantProfileStore();
  final query = LedgerChatQuery(repo, _clock);
  final analysis = LedgerChatAnalysis(repo, _clock);
  return _Harness(
    repo: repo,
    faqs: faqs,
    profile: profile,
    registry: ChatSkillRegistry([
      LedgerQuerySkill(query),
      LedgerRecordSkill(
        repository: repo,
        addManualEntry: AddManualEntry(repo, _clock),
        updateTransaction: UpdateTransaction(repo, _clock),
        clock: _clock,
        query: query,
      ),
      AssetSkill(repository: repo),
      AccountSkill(
        repository: repo,
        saveAccount: SaveAccount(repo),
        reorderAccounts: ReorderAccounts(repo),
      ),
      BudgetSkill(repository: repo, budgetStore: InMemoryBudgetStore(), clock: _clock),
      CatalogSkill(
        repository: repo,
        saveCategory: SaveCategory(repo),
        reorderCategories: ReorderCategories(repo),
      ),
      AnalysisSkill(analysis),
      AnnualBillSkill(analysis),
      InboxSkill(
        repository: repo,
        confirmDraft: ConfirmDraft(repo, _clock),
        updateDraft: UpdateDraft(repo),
        clock: _clock,
      ),
      ImageRecordSkill(),
      FaqSkill(store: faqs, saveFaq: SaveChatFaq(faqs), reorderFaqs: ReorderChatFaqs(faqs)),
      AssistantSkill(store: profile, saveName: SaveAssistantName(profile)),
    ]),
  );
}

Future<void> _tx(
  InMemoryLedgerRepository repo, {
  required String id,
  required int fen,
  required DateTime at,
  TransactionType type = TransactionType.expense,
  String categoryId = 'food',
  String merchant = '',
}) {
  return repo.saveTransaction(
    LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: at,
      accountId: 'wechat',
      categoryId: categoryId,
      merchant: merchant.isEmpty ? id : merchant,
      note: '',
      source: EntrySource.manual,
      fingerprint: id,
      createdAt: at,
      updatedAt: at,
    ),
  );
}

Future<File> _tempImage(String name, List<int> bytes) async {
  final file = File('${Directory.systemTemp.path}/$name');
  await file.writeAsBytes(bytes);
  return file;
}

void main() {
  test('domain icon labels stay aligned with the picker catalog', () {
    for (final group in categoryIconOptionGroups) {
      for (final icon in group.icons) {
        expect(categoryIconLabels[icon.key], icon.label, reason: icon.key);
      }
    }
    expect(categoryIconLabels.keys.toSet(), knownCategoryIconKeys);
  });

  group('amount range edge cases', () {
    test('accepts yuan suffix and numeric tool args', () async {
      final harness = await _harness();
      await _tx(harness.repo, id: 'big', fen: 15000, at: DateTime(2026, 12, 12));
      await _tx(harness.repo, id: 'small', fen: 2000, at: DateTime(2026, 12, 13));
      final outcome = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'query_ledger',
          arguments: '{"overYuan":"100元","type":"expense"}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(outcome.query?.expense.fen, 15000);

      final numeric = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'list_transactions',
          arguments: '{"minYuan":100}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(numeric.content, contains('"count":1'));
    });

    test('rejects conflicting exact amount and impossible ranges', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final conflict = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'query_ledger',
          arguments: '{"amountYuan":"30","minYuan":"50"}',
        ),
        enabledIds: enabled,
      );
      expect(conflict.content, '精确金额不在给定区间内');

      final impossible = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'compare_ledger',
          arguments: '{"overYuan":"100","maxYuan":"80"}',
        ),
        enabledIds: enabled,
      );
      expect(impossible.content, '金额区间无效');
      expect(impossible.compare, isNull);
    });

    test('expense amount filter still subtracts linked refunds', () async {
      final harness = await _harness();
      await _tx(harness.repo, id: 'meal', fen: 15000, at: DateTime(2026, 12, 10), merchant: '面馆');
      await _tx(
        harness.repo,
        id: 'meal-refund',
        fen: 2000,
        at: DateTime(2026, 12, 11),
        type: TransactionType.refund,
        merchant: '面馆',
      );
      await _tx(
        harness.repo,
        id: 'bus-refund',
        fen: 300,
        at: DateTime(2026, 12, 12),
        type: TransactionType.refund,
        categoryId: 'transport',
        merchant: '地铁',
      );
      final query = LedgerChatQuery(harness.repo, _clock);
      final result = await query.run(
        const ChatQuerySpec(
          period: ChatQueryPeriod.month,
          type: TransactionType.expense,
          overYuan: '100',
        ),
      );
      expect(result.expense.fen, 13000);
      expect(result.transactions.map((item) => item.id), containsAll(['meal', 'meal-refund']));
      expect(result.transactions.map((item) => item.id), isNot(contains('bus-refund')));
    });

    test('legacy query with invalid amount returns a plain error', () async {
      final harness = await _harness();
      final client = _ScriptedChatClient([
        const ChatCompletion(
          content: '{"intent":"query","reply":"我来查","query":{"period":"month","minYuan":"200","maxYuan":"10"}}',
        ),
      ]);
      final result = await harness.chat(client).call(history: const [], question: '查一下');
      expect(result.isSuccess, isTrue);
      expect(result.requireValue.reply, '最低金额不能高于最高金额');
      expect(result.requireValue.query, isNull);
    });

    test('compare today keeps amount range in titles', () async {
      final harness = await _harness();
      await _tx(harness.repo, id: 'today-big', fen: 18000, at: DateTime(2026, 12, 23, 9));
      final compared = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'compare_ledger',
          arguments: '{"period":"today","overYuan":"100"}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(compared.compare?.currentTitle, '今日超过100元收支');
      expect(compared.compare?.previousTitle, '昨日超过100元收支');
    });

    test('amount titles strip yuan suffix', () async {
      final harness = await _harness();
      final result = await LedgerChatQuery(harness.repo, _clock).run(
        const ChatQuerySpec(period: ChatQueryPeriod.month, overYuan: '100元'),
      );
      expect(result.title, '2026年12月超过100元收支');
    });

    test('income amount filter ignores refunds', () async {
      final harness = await _harness();
      await _tx(
        harness.repo,
        id: 'salary',
        fen: 200000,
        at: DateTime(2026, 12, 8),
        type: TransactionType.income,
        categoryId: 'salary',
      );
      await _tx(
        harness.repo,
        id: 'refund',
        fen: 2000,
        at: DateTime(2026, 12, 9),
        type: TransactionType.refund,
      );
      final result = await LedgerChatQuery(harness.repo, _clock).run(
        const ChatQuerySpec(
          period: ChatQueryPeriod.month,
          type: TransactionType.income,
          overYuan: '100',
        ),
      );
      expect(result.income.fen, 200000);
      expect(result.expense.fen, 0);
      expect(result.transactions.map((item) => item.id), ['salary']);
    });
  });

  group('category icon edge cases', () {
    test('rename keeps the current icon and invalid add icon is rejected', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'set_category_icon',
          arguments: '{"name":"交通","icon":"subway"}',
        ),
        enabledIds: enabled,
      );
      final renamed = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'rename_category',
          arguments: '{"name":"交通","newName":"出行","type":"expense"}',
        ),
        enabledIds: enabled,
      );
      expect(renamed.mutatedLedger, isTrue);
      final category = (await harness.repo.listCategories()).firstWhere((item) => item.id == 'transport');
      expect(category.name, '出行');
      expect(category.iconKey, 'subway');

      final invalid = await harness.registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'add_category',
          arguments: '{"name":"咖啡","type":"expense","icon":"不存在"}',
        ),
        enabledIds: enabled,
      );
      expect(invalid.mutatedLedger, isFalse);
      expect((await harness.repo.listCategories()).any((item) => item.name == '咖啡'), isFalse);
    });

    test('ambiguous icon label asks for a key and does not write', () async {
      final harness = await _harness();
      final before = (await harness.repo.listCategories()).firstWhere((item) => item.id == 'food').iconKey;
      final outcome = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'set_category_icon',
          arguments: '{"name":"餐饮","icon":"电脑"}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(outcome.content, '这个图标名称不唯一，请改用图标 key。');
      expect(
        (await harness.repo.listCategories()).firstWhere((item) => item.id == 'food').iconKey,
        before,
      );
    });

    test('disabled catalog skill hides icon tools', () async {
      final harness = await _harness();
      final client = _ScriptedChatClient([const ChatCompletion(content: '先看看别的。')]);
      await harness
          .chat(client, skills: InMemoryChatSkillStore({'catalog'}))
          .call(history: const [], question: '改图标');
      expect(client.lastTools.map((item) => item.name), isNot(contains('set_category_icon')));
    });

    test('icon key matching ignores case', () async {
      final harness = await _harness();
      final changed = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'set_category_icon',
          arguments: '{"name":"交通","icon":"Subway"}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(changed.mutatedLedger, isTrue);
      expect(
        (await harness.repo.listCategories()).firstWhere((item) => item.id == 'transport').iconKey,
        'subway',
      );
    });
  });

  group('faq and assistant edge cases', () {
    test('faq can be matched by id and ambiguous short text is rejected', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final byId = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'update_faq',
          arguments: '{"text":"faq_assets","newText":"总资产还有多少"}',
        ),
        enabledIds: enabled,
      );
      expect(byId.mutatedSettings, isTrue);
      expect((await harness.faqs.load()).any((item) => item.text == '总资产还有多少'), isTrue);

      final ambiguous = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'delete_faq',
          arguments: '{"text":"这个月"}',
        ),
        enabledIds: enabled,
      );
      expect(ambiguous.pending, isNull);
      expect(ambiguous.content, contains('没有找到这条常见问题'));
    });

    test('faq reorder accepts names and rejects incomplete order', () async {
      final harness = await _harness();
      await harness.faqs.save(const [
        ChatFaq(id: 'a', text: '问题甲', sortOrder: 1),
        ChatFaq(id: 'b', text: '问题乙', sortOrder: 2),
      ]);
      final enabled = harness.registry.enabledIds({});
      final moved = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'reorder_faqs',
          arguments: '{"names":"问题乙,问题甲"}',
        ),
        enabledIds: enabled,
      );
      expect(moved.mutatedSettings, isTrue);
      expect((await harness.faqs.load()).first.text, '问题乙');

      final incomplete = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'reorder_faqs',
          arguments: '{"texts":"问题甲"}',
        ),
        enabledIds: enabled,
      );
      expect(incomplete.mutatedSettings, isFalse);
      expect((await harness.faqs.load()).first.text, '问题乙');
    });

    test('cancel keeps faq and confirming a missing faq fails', () async {
      final harness = await _harness();
      final chat = harness.chat(_ScriptedChatClient(const []));
      final asked = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'delete_faq',
          arguments: '{"text":"这个月花了多少"}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      final cancelled = chat.cancelPending(asked.pending!);
      expect(cancelled.reply, contains('已取消'));
      expect((await harness.faqs.load()).any((item) => item.text == '这个月花了多少'), isTrue);

      await harness.faqs.save([
        for (final item in await harness.faqs.load())
          if (item.text != '这个月花了多少') item,
      ]);
      final missing = await chat.confirmPending(asked.pending!);
      expect(missing.isFailure, isTrue);
      expect(missing.failure.message, '这条常见问题不存在');
    });

    test('assistant rename accepts twelve characters and get name reads store', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final renamed = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'rename_assistant',
          arguments: '{"name":"一二三四五六七八九十甲乙"}',
        ),
        enabledIds: enabled,
      );
      expect(renamed.mutatedSettings, isTrue);
      final current = await harness.registry.execute(
        call: const ChatToolCall(id: '2', name: 'get_assistant_name', arguments: '{}'),
        enabledIds: enabled,
      );
      expect(current.content, contains('一二三四五六七八九十甲乙'));
    });

    test('write claim without tool does not pretend settings changed', () async {
      final harness = await _harness();
      final client = _ScriptedChatClient([
        const ChatCompletion(content: '已修改助手名字。'),
      ]);
      final result = await harness.chat(client).call(history: const [], question: '改名');
      expect(result.requireValue.reply, '这次没有真正写入账本。请再说一次要做的操作。');
      expect((await harness.profile.load()).name, AssistantProfile.defaultName);
    });

    test('successful settings write keeps a completed-write reply', () async {
      final harness = await _harness();
      final client = _ScriptedChatClient([
        const ChatCompletion(
          content: '',
          toolCalls: [
            ChatToolCall(id: '1', name: 'rename_assistant', arguments: '{"name":"阿账"}'),
          ],
        ),
        const ChatCompletion(content: '已修改助手名字。'),
      ]);
      final result = await harness.chat(client).call(history: const [], question: '改名');
      expect(result.requireValue.reply, '已修改助手名字。');
      expect(result.requireValue.mutatedSettings, isTrue);
      expect((await harness.profile.load()).name, '阿账');
    });
  });

  group('multi image edge cases', () {
    test('missing file fails the batch item and same bytes are treated as duplicate', () async {
      final harness = await _harness();
      final first = await _tempImage('edge-bill-a.png', const [1, 2, 3, 4]);
      final copy = await _tempImage('edge-bill-a-copy.png', const [1, 2, 3, 4]);
      addTearDown(() async {
        if (await first.exists()) await first.delete();
        if (await copy.exists()) await copy.delete();
      });

      final missing = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePaths: [first.path, '${Directory.systemTemp.path}/edge-missing-bill.png'],
          );
      expect(missing.requireValue.reply, contains('失败 1 张'));
      expect((await harness.repo.listTransactions()), hasLength(1));

      final duplicated = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePaths: [copy.path, first.path],
          );
      expect(duplicated.requireValue.reply, contains('重复'));
    });

    test('blank image paths fall back to the single image path', () async {
      final harness = await _harness();
      final file = await _tempImage('edge-bill-b.png', const [9, 8, 7, 6]);
      addTearDown(() async {
        if (await file.exists()) await file.delete();
      });
      final result = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePath: file.path,
            imagePaths: const ['', '  '],
          );
      expect(result.requireValue.recorded?.merchant, '全家便利店');
    });

    test('all unreadable multi images fail without writing', () async {
      final harness = await _harness();
      final emptyA = await _tempImage('edge-empty-a.png', const []);
      final emptyB = await _tempImage('edge-empty-b.png', const []);
      addTearDown(() async {
        if (await emptyA.exists()) await emptyA.delete();
        if (await emptyB.exists()) await emptyB.delete();
      });
      final result = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePaths: [emptyA.path, emptyB.path],
          );
      expect(result.isFailure, isTrue);
      expect(result.failure.message, '截图读取失败');
      expect(await harness.repo.listTransactions(), isEmpty);
    });
  });
}
