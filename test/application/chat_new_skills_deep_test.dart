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
import 'package:bookkeeping/domain/chat/entities/chat_turn.dart';
import 'package:bookkeeping/domain/chat/parsers/chat_action_parser.dart';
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
    if (imagePath.contains('bad')) {
      return const Success(RecognizedText(fullText: '无法识别的图片', lines: ['无法识别的图片']));
    }
    final amount = imagePath.contains('bill-b')
        ? '16.00'
        : imagePath.contains('bill-c')
            ? '22.00'
            : imagePath.contains('bill-d')
                ? '19.50'
                : '28.00';
    final merchant = imagePath.contains('bill-b')
        ? '全家便利店'
        : imagePath.contains('bill-c')
            ? '喜茶'
            : imagePath.contains('bill-d')
                ? '地铁出行'
                : '瑞幸咖啡';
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
  final registry = ChatSkillRegistry([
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
    BudgetSkill(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      clock: _clock,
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
      confirmDraft: ConfirmDraft(repo, _clock),
      updateDraft: UpdateDraft(repo),
      clock: _clock,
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
  return _Harness(repo: repo, faqs: faqs, profile: profile, registry: registry);
}

Future<void> _tx(
  InMemoryLedgerRepository repo, {
  required String id,
  required int fen,
  required DateTime at,
  TransactionType type = TransactionType.expense,
  String categoryId = 'food',
}) {
  return repo.saveTransaction(
    LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: at,
      accountId: 'wechat',
      categoryId: categoryId,
      merchant: id,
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
  group('amount range query', () {
    test('min max over and under filter local totals', () async {
      final harness = await _harness();
      await _tx(harness.repo, id: 'small', fen: 5000, at: DateTime(2026, 12, 10));
      await _tx(harness.repo, id: 'mid', fen: 10000, at: DateTime(2026, 12, 11));
      await _tx(harness.repo, id: 'large', fen: 15000, at: DateTime(2026, 12, 12));
      final query = LedgerChatQuery(harness.repo, _clock);

      final over = await query.run(
        const ChatQuerySpec(period: ChatQueryPeriod.month, overYuan: '100'),
      );
      expect(over.expense.fen, 15000);
      expect(over.title, contains('超过100元'));

      final under = await query.run(
        const ChatQuerySpec(period: ChatQueryPeriod.month, underYuan: '100'),
      );
      expect(under.expense.fen, 5000);

      final range = await query.run(
        const ChatQuerySpec(period: ChatQueryPeriod.month, minYuan: '50', maxYuan: '100'),
      );
      expect(range.expense.fen, 15000);

      final listed = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'list_transactions',
          arguments: '{"minYuan":"100","maxYuan":"150"}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(listed.content, contains('"count":2'));
      expect(listed.query?.expense.fen, 25000);
    });

    test('invalid amount bounds do not invent totals', () async {
      final harness = await _harness();
      await _tx(harness.repo, id: 'mid', fen: 10000, at: DateTime(2026, 12, 11));
      final enabled = harness.registry.enabledIds({});

      final inverted = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'query_ledger',
          arguments: '{"minYuan":"200","maxYuan":"100"}',
        ),
        enabledIds: enabled,
      );
      expect(inverted.content, '最低金额不能高于最高金额');
      expect(inverted.query, isNull);

      final negative = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'find_transactions',
          arguments: '{"overYuan":"-1"}',
        ),
        enabledIds: enabled,
      );
      expect(negative.content, '金额不能为负数');

      final bad = await harness.registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'compare_ledger',
          arguments: '{"minYuan":"abc"}',
        ),
        enabledIds: enabled,
      );
      expect(bad.content, '金额格式不正确');
      expect(bad.compare, isNull);
    });

    test('legacy query json keeps amount filters', () {
      final action = ChatActionParser.parse(
        '{"intent":"query","reply":"查一下","query":{"period":"month","overYuan":"100","maxYuan":"300"}}',
      );
      expect(action.query?.overYuan, '100');
      expect(action.query?.maxYuan, '300');
    });
  });

  group('category icons', () {
    test('lists icons and changes a category icon by chinese label', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final listed = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'list_category_icons',
          arguments: '{"keyword":"饮食"}',
        ),
        enabledIds: enabled,
      );
      expect(listed.content, contains('餐饮'));
      expect(listed.content, contains('restaurant'));

      final ambiguousIcons = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1b',
          name: 'list_category_icons',
          arguments: '{"keyword":"电脑"}',
        ),
        enabledIds: enabled,
      );
      expect(ambiguousIcons.content, contains('computer'));
      expect(ambiguousIcons.content, contains('laptop'));

      final changed = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'set_category_icon',
          arguments: '{"name":"交通","icon":"地铁"}',
        ),
        enabledIds: enabled,
      );
      expect(changed.mutatedLedger, isTrue);
      final transport = (await harness.repo.listCategories()).firstWhere((item) => item.id == 'transport');
      expect(transport.iconKey, 'subway');
    });

    test('unknown icon or category does not write', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final before = (await harness.repo.listCategories()).firstWhere((item) => item.id == 'food').iconKey;

      final unknownIcon = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'set_category_icon',
          arguments: '{"name":"餐饮","icon":"不存在的图标"}',
        ),
        enabledIds: enabled,
      );
      expect(unknownIcon.mutatedLedger, isFalse);
      expect(unknownIcon.content, contains('没有找到这个分类图标'));

      final ambiguous = await harness.registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'set_category_icon',
          arguments: '{"name":"餐饮","icon":"电脑"}',
        ),
        enabledIds: enabled,
      );
      expect(ambiguous.mutatedLedger, isFalse);
      expect(ambiguous.content, '这个图标名称不唯一，请改用图标 key。');

      final unknownCategory = await harness.registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'set_category_icon',
          arguments: '{"name":"没有这个分类","icon":"餐饮"}',
        ),
        enabledIds: enabled,
      );
      expect(unknownCategory.content, contains('没有找到这个分类'));
      expect(
        (await harness.repo.listCategories()).firstWhere((item) => item.id == 'food').iconKey,
        before,
      );
    });

    test('add category accepts icon and list includes icon label', () async {
      final harness = await _harness();
      final added = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'add_category',
          arguments: '{"name":"咖啡","type":"expense","icon":"咖啡"}',
        ),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(added.mutatedLedger, isTrue);
      final created = (await harness.repo.listCategories()).firstWhere((item) => item.name == '咖啡');
      expect(created.iconKey, 'coffee');

      final listed = await harness.registry.execute(
        call: const ChatToolCall(id: '2', name: 'list_categories', arguments: '{}'),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(listed.content, contains('coffee'));
    });

    test('resolveCategoryIconKey matches key label and unique fuzzy text', () {
      expect(resolveCategoryIconKey('restaurant'), 'restaurant');
      expect(resolveCategoryIconKey('餐饮'), 'restaurant');
      expect(resolveCategoryIconKey('地铁出行'), 'subway');
      expect(resolveCategoryIconKey('电脑'), isNull);
      expect(resolveCategoryIconKey('不存在'), isNull);
    });
  });

  group('faq skill', () {
    test('adds updates and reorders faqs', () async {
      final harness = await _harness();
      await harness.faqs.save(const []);
      final enabled = harness.registry.enabledIds({});

      final added = await harness.registry.execute(
        call: const ChatToolCall(id: '1', name: 'add_faq', arguments: '{"text":"今天花了多少"}'),
        enabledIds: enabled,
      );
      expect(added.mutatedSettings, isTrue);
      await harness.registry.execute(
        call: const ChatToolCall(id: '2', name: 'add_faq', arguments: '{"text":"资产多少"}'),
        enabledIds: enabled,
      );

      final updated = await harness.registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'update_faq',
          arguments: '{"text":"今天花了多少","newText":"今日支出多少"}',
        ),
        enabledIds: enabled,
      );
      expect(updated.mutatedSettings, isTrue);

      final reordered = await harness.registry.execute(
        call: const ChatToolCall(
          id: '4',
          name: 'reorder_faqs',
          arguments: '{"texts":"资产多少,今日支出多少"}',
        ),
        enabledIds: enabled,
      );
      expect(reordered.mutatedSettings, isTrue);
      expect((await harness.faqs.load()).first.text, '资产多少');
    });

    test('duplicate empty and too long faqs are rejected', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final duplicate = await harness.registry.execute(
        call: const ChatToolCall(id: '1', name: 'add_faq', arguments: '{"text":"这个月花了多少"}'),
        enabledIds: enabled,
      );
      expect(duplicate.content, contains('existed'));
      expect(duplicate.mutatedSettings, isFalse);

      final empty = await harness.registry.execute(
        call: const ChatToolCall(id: '2', name: 'add_faq', arguments: '{"text":"   "}'),
        enabledIds: enabled,
      );
      expect(empty.content, '请填写常见问题');

      final tooLong = await harness.registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'add_faq',
          arguments: '{"text":"一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十多"}',
        ),
        enabledIds: enabled,
      );
      expect(tooLong.content, '常见问题最多 40 个字');
    });

    test('delete and reset faqs wait for confirmation', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final asked = await harness.registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'delete_faq',
          arguments: '{"text":"这个月花了多少"}',
        ),
        enabledIds: enabled,
      );
      expect(asked.pending?.kind, ChatPendingKind.deleteFaq);
      expect((await harness.faqs.load()).any((item) => item.text == '这个月花了多少'), isTrue);

      final confirmed = await harness.chat(_ScriptedChatClient(const [])).confirmPending(asked.pending!);
      expect(confirmed.requireValue.mutatedSettings, isTrue);
      expect((await harness.faqs.load()).any((item) => item.text == '这个月花了多少'), isFalse);

      await harness.faqs.save(const [
        ChatFaq(id: 'custom', text: '自定义问题', sortOrder: 1),
      ]);
      final resetAsked = await harness.registry.execute(
        call: const ChatToolCall(id: '2', name: 'reset_faqs', arguments: '{}'),
        enabledIds: enabled,
      );
      expect(resetAsked.pending?.kind, ChatPendingKind.resetFaqs);
      expect((await harness.faqs.load()).single.text, '自定义问题');

      final reset = await harness.chat(_ScriptedChatClient(const [])).confirmPending(resetAsked.pending!);
      expect(reset.requireValue.reply, contains('默认常见问题'));
      expect((await harness.faqs.load()).length, ChatFaq.defaults.length);
    });
  });

  group('assistant name skill', () {
    test('renames assistant and rejects invalid names', () async {
      final harness = await _harness();
      final enabled = harness.registry.enabledIds({});
      final renamed = await harness.registry.execute(
        call: const ChatToolCall(id: '1', name: 'rename_assistant', arguments: '{"name":"阿账"}'),
        enabledIds: enabled,
      );
      expect(renamed.mutatedSettings, isTrue);
      expect((await harness.profile.load()).name, '阿账');

      final empty = await harness.registry.execute(
        call: const ChatToolCall(id: '2', name: 'rename_assistant', arguments: '{"name":"  "}'),
        enabledIds: enabled,
      );
      expect(empty.content, '请填写助手名字');
      expect((await harness.profile.load()).name, '阿账');

      final tooLong = await harness.registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'rename_assistant',
          arguments: '{"name":"这是一个超过十二个字的名字啊"}',
        ),
        enabledIds: enabled,
      );
      expect(tooLong.content, '助手名字最多 12 个字');
    });

    test('reset assistant name waits for confirmation', () async {
      final harness = await _harness();
      await harness.profile.save(const AssistantProfile(name: '阿账'));
      final asked = await harness.registry.execute(
        call: const ChatToolCall(id: '1', name: 'reset_assistant_name', arguments: '{}'),
        enabledIds: harness.registry.enabledIds({}),
      );
      expect(asked.pending?.kind, ChatPendingKind.resetAssistantName);
      expect((await harness.profile.load()).name, '阿账');

      final confirmed = await harness.chat(_ScriptedChatClient(const [])).confirmPending(asked.pending!);
      expect(confirmed.requireValue.reply, contains(AssistantProfile.defaultName));
      expect((await harness.profile.load()).name, AssistantProfile.defaultName);
    });
  });

  group('chat wiring', () {
    test('disabled faq and assistant skills hide their tools', () async {
      final harness = await _harness();
      final client = _ScriptedChatClient([
        const ChatCompletion(content: '先看看别的。'),
      ]);
      await harness
          .chat(client, skills: InMemoryChatSkillStore({'faqs', 'assistant'}))
          .call(history: const [], question: '看看技能');
      final names = client.lastTools.map((item) => item.name);
      expect(names, isNot(contains('list_faqs')));
      expect(names, isNot(contains('rename_assistant')));
      expect(names, contains('set_category_icon'));
    });

    test('chat rename assistant marks settings mutation', () async {
      final harness = await _harness();
      final client = _ScriptedChatClient([
        const ChatCompletion(
          content: '',
          toolCalls: [
            ChatToolCall(id: '1', name: 'rename_assistant', arguments: '{"name":"阿账"}'),
          ],
        ),
        const ChatCompletion(content: '已经改好了。'),
      ]);
      final result = await harness.chat(client).call(history: const [], question: '以后叫你阿账');
      expect(result.requireValue.mutatedSettings, isTrue);
      expect((await harness.profile.load()).name, '阿账');
    });
  });

  group('multi image chat', () {
    test('posts two distinct screenshots and keeps single image path', () async {
      final harness = await _harness();
      final first = await _tempImage('chat-multi-bill-a.png', const [1, 2, 3, 4]);
      final second = await _tempImage('chat-multi-bill-b.png', const [5, 6, 7, 8]);
      addTearDown(() async {
        if (await first.exists()) await first.delete();
        if (await second.exists()) await second.delete();
      });

      final single = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePath: first.path,
          );
      expect(single.requireValue.recorded?.merchant, '瑞幸咖啡');

      final many = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePaths: [second.path],
          );
      expect(many.requireValue.recorded?.merchant, '全家便利店');

      final third = await _tempImage('chat-multi-bill-c.png', const [9, 9, 9, 9]);
      final fourth = await _tempImage('chat-multi-bill-d.png', const [8, 8, 8, 8]);
      addTearDown(() async {
        if (await third.exists()) await third.delete();
        if (await fourth.exists()) await fourth.delete();
      });
      final batch = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '这两张一起记',
            imagePaths: [third.path, fourth.path],
          );
      expect(batch.requireValue.mutatedLedger, isTrue);
      expect(batch.requireValue.reply, contains('已处理 2 张'));
      expect((await harness.repo.listTransactions()).length, 4);
    });

    test('skips extra images and reports unreadable files', () async {
      final harness = await _harness();
      final files = <File>[];
      for (var i = 0; i < 10; i++) {
        files.add(await _tempImage('chat-multi-limit-$i.png', [i + 1, 2, 3, 4]));
      }
      final empty = await _tempImage('chat-multi-empty.png', const []);
      addTearDown(() async {
        for (final file in [...files, empty]) {
          if (await file.exists()) await file.delete();
        }
      });

      final limited = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePaths: [for (final file in files) file.path],
          );
      expect(limited.requireValue.reply, contains('一次最多识别 9 张'));

      final mixed = await harness.chat(_ScriptedChatClient(const [])).call(
            history: const [],
            question: '',
            imagePaths: [empty.path, files.first.path],
          );
      expect(mixed.isSuccess, isTrue);
    });

    test('disabled image skill rejects multi image bookkeeping', () async {
      final harness = await _harness();
      final first = await _tempImage('chat-multi-off-bill-a.png', const [1, 1, 1, 1]);
      final second = await _tempImage('chat-multi-off-bill-b.png', const [2, 2, 2, 2]);
      addTearDown(() async {
        if (await first.exists()) await first.delete();
        if (await second.exists()) await second.delete();
      });
      final result = await harness
          .chat(
            _ScriptedChatClient(const []),
            skills: InMemoryChatSkillStore({'image_record'}),
          )
          .call(history: const [], question: '', imagePaths: [first.path, second.path]);
      expect(result.isFailure, isTrue);
      expect(result.failure.message, '图片记账技能已关闭');
    });
  });
}
