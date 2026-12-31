import 'package:bookkeeping/application/capture/capture_commands.dart';
import 'package:bookkeeping/application/chat/chat_commands.dart';
import 'package:bookkeeping/application/chat/chat_pending_executor.dart';
import 'package:bookkeeping/application/chat/ledger_chat_analysis.dart';
import 'package:bookkeeping/application/chat/ledger_chat_query.dart';
import 'package:bookkeeping/application/chat/skills/account_skill.dart';
import 'package:bookkeeping/application/chat/skills/analysis_skill.dart';
import 'package:bookkeeping/application/chat/assistant_profile_commands.dart';
import 'package:bookkeeping/application/chat/chat_faq_commands.dart';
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
import 'package:bookkeeping/domain/chat/entities/chat_completion.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_tool.dart';
import 'package:bookkeeping/domain/chat/ports/model_chat_client.dart';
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

const _ready = ModelSettings(
  enabled: true,
  baseUrl: 'https://example.com/v1',
  apiKey: 'test-key',
  model: 'demo-model',
);

final _clock = FixedClock(DateTime(2026, 12, 23, 12));

ChatSkillRegistry _registry(InMemoryLedgerRepository repo, {Clock? clock}) {
  final used = clock ?? _clock;
  final query = LedgerChatQuery(repo, used);
  final analysis = LedgerChatAnalysis(repo, used);
  final faqs = InMemoryChatFaqStore();
  final profile = InMemoryAssistantProfileStore();
  return ChatSkillRegistry([
    LedgerQuerySkill(query),
    LedgerRecordSkill(
      repository: repo,
      addManualEntry: AddManualEntry(repo, used),
      updateTransaction: UpdateTransaction(repo, used),
      clock: used,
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
      clock: used,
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
      confirmDraft: ConfirmDraft(repo, used),
      updateDraft: UpdateDraft(repo),
      clock: used,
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
  InMemoryChatSkillStore? skills,
}) {
  return ChatWithLedger(
    repository: repo,
    settingsStore: InMemoryModelSettingsStore(_ready),
    chatClient: client,
    registry: _registry(repo),
    skillStore: skills ?? InMemoryChatSkillStore(),
    ingestCapture: IngestCapture(
      repository: repo,
      recognizer: _UnusedRecognizer(),
      fileStore: _UnusedFileStore(),
      clock: _clock,
    ),
    pendingExecutor: ChatPendingExecutor(
      repository: repo,
      deleteTransaction: DeleteTransaction(repo),
      discardDraft: DiscardDraft(repo),
      deleteCategory: DeleteCategory(repo),
      deleteAccount: DeleteAccount(repo),
      budgetStore: InMemoryBudgetStore(),
      clock: _clock,
    ),
    clock: _clock,
  );
}

class _UnusedRecognizer implements TextRecognizer {
  @override
  Future<Result<RecognizedText>> recognize(String imagePath) {
    throw UnimplementedError();
  }
}

class _UnusedFileStore implements CaptureFileStore {
  @override
  Future<String> persistTempCopy(String sourcePath) async => sourcePath;

  @override
  Future<void> deleteIfExists(String path) async {}
}

Future<void> _tx(
  InMemoryLedgerRepository repo, {
  required String id,
  required TransactionType type,
  required int fen,
  required DateTime at,
  required String categoryId,
  String accountId = 'wechat',
  String? counterAccountId,
}) {
  return repo.saveTransaction(
    LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: at,
      accountId: accountId,
      counterAccountId: counterAccountId,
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

void main() {
  late InMemoryLedgerRepository repo;
  late ChatSkillRegistry registry;
  late LedgerChatAnalysis analysis;

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    registry = _registry(repo);
    analysis = LedgerChatAnalysis(repo, _clock);
  });

  Future<void> seedYear() async {
    await _tx(repo, id: 'e-dec-food', type: TransactionType.expense, fen: 3000, at: DateTime(2026, 12, 10), categoryId: 'food');
    await _tx(repo, id: 'r-dec-food', type: TransactionType.refund, fen: 500, at: DateTime(2026, 12, 11), categoryId: 'food');
    await _tx(repo, id: 'e-dec-trans', type: TransactionType.expense, fen: 800, at: DateTime(2026, 12, 18), categoryId: 'transport');
    await _tx(repo, id: 'e-nov', type: TransactionType.expense, fen: 1200, at: DateTime(2026, 11, 8), categoryId: 'transport');
    await _tx(repo, id: 'i-dec', type: TransactionType.income, fen: 8000, at: DateTime(2026, 12, 5), categoryId: 'salary', accountId: 'bank');
    await _tx(repo, id: 't-dec', type: TransactionType.transfer, fen: 2000, at: DateTime(2026, 12, 6), categoryId: 'other', accountId: 'wechat', counterAccountId: 'cash');
    await _tx(repo, id: 'e-2025', type: TransactionType.expense, fen: 900, at: DateTime(2025, 3, 2), categoryId: 'food');
    await _tx(repo, id: 'e-week-out', type: TransactionType.expense, fen: 400, at: DateTime(2026, 12, 16), categoryId: 'daily');
    await _tx(repo, id: 'e-week-in', type: TransactionType.expense, fen: 600, at: DateTime(2026, 12, 17), categoryId: 'daily');
  }

  group('analysis year trend', () {
    test('defaults to current year and stops at current month', () async {
      await seedYear();
      final result = await analysis.yearTrend();
      expect(result.title, '2026年趋势');
      expect(result.trend, hasLength(12));
      expect(result.trend[10].expense.fen, 1200);
      expect(result.trend[11].expense.fen, 3000 - 500 + 800 + 600 + 400);
      expect(result.trend[11].income.fen, 8000);
    });

    test('past year keeps twelve months and ignores other years', () async {
      await seedYear();
      final result = await analysis.yearTrend(year: 2025);
      expect(result.title, '2025年趋势');
      expect(result.trend, hasLength(12));
      expect(result.trend[2].expense.fen, 900);
      expect(result.trend[11].expense.fen, 0);
    });

    test('march clock only returns months up to march', () async {
      await seedYear();
      final march = LedgerChatAnalysis(repo, FixedClock(DateTime(2026, 3, 8)));
      final result = await march.yearTrend();
      expect(result.trend, hasLength(3));
      expect(result.trend.last.label, '3月');
    });

    test('rejects future years and accepts any past year', () async {
      await seedYear();
      // 未来的年份仍然拒绝。
      await expectLater(analysis.yearTrend(year: 2027), throwsArgumentError);
      // 过去的年份没有下限；没有账的年份是 12 个月的 0。
      final empty = await analysis.yearTrend(year: 2019);
      expect(empty.title, '2019年趋势');
      expect(empty.trend, hasLength(12));
      expect(empty.trend.every((month) => month.expense.fen == 0), isTrue);
      expect(empty.trend.every((month) => month.income.fen == 0), isTrue);
    });

    test('analyses years before 2020 that have bills', () async {
      await seedYear();
      await _tx(repo, id: 'e-2019', type: TransactionType.expense, fen: 1234, at: DateTime(2019, 3, 2), categoryId: 'food');
      final result = await analysis.yearTrend(year: 2019);
      expect(result.title, '2019年趋势');
      expect(result.trend, hasLength(12));
      expect(result.trend[2].expense.fen, 1234);
      // 其它月份是 0，也没有把别的年份算进来。
      expect(result.trend[11].expense.fen, 0);
    });

    test('month share accepts months before 2020', () async {
      await seedYear();
      await _tx(repo, id: 'e-2018', type: TransactionType.expense, fen: 800, at: DateTime(2018, 7, 15), categoryId: 'food');
      final result = await analysis.categoryShare(period: 'month', month: DateTime(2018, 7));
      expect(result.total.fen, 800);
      expect(result.shares.single.categoryName, '餐饮');
    });
  });

  group('analysis category share', () {
    test('month share subtracts refunds and skips transfers', () async {
      await seedYear();
      final result = await analysis.categoryShare(period: 'month', month: DateTime(2026, 12));
      expect(result.title, '2026年12月支出分类占比');
      expect(result.total.fen, 3000 - 500 + 800 + 600 + 400);
      expect(result.shares.first.categoryName, '餐饮');
      expect(result.shares.map((item) => item.categoryName), containsAll(['餐饮', '交通', '日用']));
      final food = result.shares.firstWhere((item) => item.categoryName == '餐饮');
      expect(food.amount.fen, 2500);
    });

    test('week share uses last seven days including today', () async {
      await seedYear();
      final result = await analysis.categoryShare(period: 'week');
      expect(result.title, '近7天支出分类占比');
      expect(result.shares.any((item) => item.categoryName == '日用' && item.amount.fen == 600), isTrue);
      expect(result.shares.any((item) => item.amount.fen == 400), isFalse);
    });

    test('income share only counts income categories', () async {
      await seedYear();
      final result = await analysis.categoryShare(
        period: 'year',
        year: 2026,
        type: TransactionType.income,
      );
      expect(result.title, '2026年收入分类占比');
      expect(result.total.fen, 8000);
      expect(result.shares.single.categoryName, '工资');
      expect(result.shares.single.percent, '100.0%');
    });

    test('refund larger than category spend does not break remaining percents', () async {
      await _tx(repo, id: 'food', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 12, 2), categoryId: 'food');
      await _tx(repo, id: 'refund', type: TransactionType.refund, fen: 1500, at: DateTime(2026, 12, 3), categoryId: 'food');
      await _tx(repo, id: 'bus', type: TransactionType.expense, fen: 1000, at: DateTime(2026, 12, 4), categoryId: 'transport');
      final result = await analysis.categoryShare(period: 'month', month: DateTime(2026, 12));
      expect(result.shares, hasLength(1));
      expect(result.shares.single.categoryName, '交通');
      expect(result.total.fen, 1000);
      expect(result.shares.single.percent, '100.0%');
    });

    test('empty period returns zero total', () async {
      final result = await analysis.categoryShare(period: 'month', month: DateTime(2026, 10));
      expect(result.total.fen, 0);
      expect(result.shares, isEmpty);
    });
  });

  group('annual bills', () {
    test('summarizes year and monthly balances', () async {
      await seedYear();
      final result = await analysis.annualBills(year: 2026);
      expect(result.year, 2026);
      expect(result.income.fen, 8000);
      expect(result.expense.fen, 1200 + 3000 - 500 + 800 + 600 + 400);
      expect(result.balance.fen, result.income.fen - result.expense.fen);
      expect(result.months, hasLength(12));
      expect(result.months[10].expense.fen, 1200);
    });

    test('past year includes december', () async {
      await seedYear();
      final result = await analysis.annualBills(year: 2025);
      expect(result.months, hasLength(12));
      expect(result.expense.fen, 900);
    });
  });

  group('tool argument text variants', () {
    test('year trend accepts 2025年 and 2025.0', () async {
      await seedYear();
      final enabled = registry.enabledIds({});
      final chinese = await registry.execute(
        call: const ChatToolCall(id: '1', name: 'query_year_trend', arguments: '{"year":"2025年"}'),
        enabledIds: enabled,
      );
      expect(chinese.analysis?.title, '2025年趋势');
      expect(chinese.analysis?.trend[2].expense.fen, 900);

      final decimal = await registry.execute(
        call: const ChatToolCall(id: '2', name: 'query_year_trend', arguments: '{"year":2025.0}'),
        enabledIds: enabled,
      );
      expect(decimal.analysis?.title, '2025年趋势');
    });

    test('invalid year tool call does not silently use current year', () async {
      await seedYear();
      final outcome = await registry.execute(
        call: const ChatToolCall(id: '1', name: 'query_annual_bills', arguments: '{"year":2027}'),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.annualBill, isNull);
      expect(outcome.content, contains('年份'));
    });

    test('category share accepts chinese period type and month text', () async {
      await seedYear();
      final enabled = registry.enabledIds({});
      final month = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'query_category_share',
          arguments: '{"period":"月","month":"2026年11月","type":"支出"}',
        ),
        enabledIds: enabled,
      );
      expect(month.analysis?.title, '2026年11月支出分类占比');
      expect(month.analysis?.total.fen, 1200);

      final week = await registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'query_category_share',
          arguments: '{"period":"近7天","type":"支出"}',
        ),
        enabledIds: enabled,
      );
      expect(week.analysis?.title, '近7天支出分类占比');

      final year = await registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'query_category_share',
          arguments: '{"period":"今年","year":"2026","type":"收入"}',
        ),
        enabledIds: enabled,
      );
      expect(year.analysis?.title, '2026年收入分类占比');
    });

    test('future month is rejected instead of falling back to this month', () async {
      await seedYear();
      final outcome = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'query_category_share',
          arguments: '{"period":"month","month":"2027-01"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.analysis, isNull);
      expect(outcome.content, contains('月份'));
    });
  });

  group('category reorder', () {
    test('accepts chinese type and顿号 names', () async {
      final names = [
        for (final item in await repo.listCategories())
          if (item.type == TransactionType.expense) item.name,
      ];
      final rotated = [...names.skip(1), names.first];
      final outcome = await registry.execute(
        call: ChatToolCall(
          id: '1',
          name: 'reorder_categories',
          arguments: '{"type":"支出","names":"${rotated.join('、')}"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.mutatedLedger, isTrue);
      final expense = [
        for (final item in await repo.listCategories())
          if (item.type == TransactionType.expense) item,
      ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect(expense.first.name, names[1]);
    });

    test('moves a category before another one', () async {
      final outcome = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'reorder_categories',
          arguments: '{"type":"expense","name":"购物","before":"餐饮"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.mutatedLedger, isTrue);
      final expense = [
        for (final item in await repo.listCategories())
          if (item.type == TransactionType.expense) item,
      ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect(expense.first.name, '购物');
    });

    test('infers type when the category name is unique', () async {
      final outcome = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'reorder_categories',
          arguments: '{"name":"交通","position":1}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.mutatedLedger, isTrue);
      final expense = [
        for (final item in await repo.listCategories())
          if (item.type == TransactionType.expense) item,
      ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect(expense.first.name, '交通');
    });

    test('rejects incomplete names and unknown categories', () async {
      final incomplete = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'reorder_categories',
          arguments: '{"type":"expense","names":"餐饮,交通"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(incomplete.mutatedLedger, isFalse);

      final unknown = await registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'reorder_categories',
          arguments: '{"type":"expense","name":"不存在的分类","position":1}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(unknown.mutatedLedger, isFalse);
    });

    test('rejects invalid position', () async {
      final before = [
        for (final item in await repo.listCategories())
          if (item.type == TransactionType.expense) item.name,
      ];
      final outcome = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'reorder_categories',
          arguments: '{"type":"expense","name":"交通","position":0}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.mutatedLedger, isFalse);
      final after = [
        for (final item in await repo.listCategories())
          if (item.type == TransactionType.expense) item.name,
      ];
      expect(after, before);
    });
  });

  group('payment methods', () {
    test('lists accounts in current order', () async {
      final outcome = await registry.execute(
        call: const ChatToolCall(id: '1', name: 'list_accounts', arguments: '{}'),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.content, contains('微信'));
      expect(outcome.content, contains('"order":1'));
    });

    test('adds renames and rejects duplicate or oversized names', () async {
      final added = await registry.execute(
        call: const ChatToolCall(id: '1', name: 'add_account', arguments: '{"name":"饭卡"}'),
        enabledIds: registry.enabledIds({}),
      );
      expect(added.mutatedLedger, isTrue);

      final existed = await registry.execute(
        call: const ChatToolCall(id: '2', name: 'add_account', arguments: '{"name":"饭卡"}'),
        enabledIds: registry.enabledIds({}),
      );
      expect(existed.mutatedLedger, isFalse);
      expect(existed.content, contains('existed'));

      final tooLong = await registry.execute(
        call: const ChatToolCall(id: '3', name: 'add_account', arguments: '{"name":"这是一个非常非常长的支付方式"}'),
        enabledIds: registry.enabledIds({}),
      );
      expect(tooLong.mutatedLedger, isFalse);
      expect(tooLong.content, contains('12'));

      final renamed = await registry.execute(
        call: const ChatToolCall(
          id: '4',
          name: 'rename_account',
          arguments: '{"name":"饭卡","newName":"食堂卡"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(renamed.mutatedLedger, isTrue);
      expect((await repo.listAccounts()).any((item) => item.name == '食堂卡'), isTrue);
    });

    test('does not fuzzy-match an ambiguous short name', () async {
      await SaveAccount(repo).call(name: '支付');
      final outcome = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'rename_account',
          arguments: '{"name":"支付","newName":"零钱"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect((await repo.listAccounts()).any((item) => item.name == '零钱'), isTrue);
      expect((await repo.listAccounts()).any((item) => item.name == '支付宝'), isTrue);
      expect(outcome.mutatedLedger, isTrue);
    });

    test('partial unique name can still match', () async {
      final outcome = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'rename_account',
          arguments: '{"name":"支付","newName":"支付宝余额"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.mutatedLedger, isTrue);
      expect((await repo.listAccounts()).any((item) => item.name == '支付宝余额'), isTrue);
    });

    test('delete waits for confirmation and keeps the last account', () async {
      final asked = await registry.execute(
        call: const ChatToolCall(id: '1', name: 'delete_account', arguments: '{"name":"银行卡"}'),
        enabledIds: registry.enabledIds({}),
      );
      expect(asked.pending?.kind.name, 'deleteAccount');
      expect((await repo.listAccounts()).any((item) => item.name == '银行卡'), isTrue);

      final chat = _chat(
        repo: repo,
        client: _ScriptedChatClient([
          const ChatCompletion(
            content: '',
            toolCalls: [
              ChatToolCall(id: 'c1', name: 'delete_account', arguments: '{"name":"银行卡"}'),
            ],
          ),
          const ChatCompletion(content: '请确认是否删除银行卡。'),
        ]),
      );
      final turn = await chat.call(history: const [], question: '删除银行卡这个支付方式');
      expect(turn.requireValue.pending, isNotNull);
      await chat.confirmPending(turn.requireValue.pending!);
      expect((await repo.listAccounts()).any((item) => item.name == '银行卡'), isFalse);

      for (final account in [...await repo.listAccounts()]) {
        if ((await repo.listAccounts()).length <= 1) break;
        await DeleteAccount(repo).call(account.id);
      }
      final last = await registry.execute(
        call: ChatToolCall(
          id: '2',
          name: 'delete_account',
          arguments: '{"name":"${(await repo.listAccounts()).single.name}"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(last.pending, isNull);
      expect(last.content, contains('至少保留'));
    });

    test('reorders by json array, position and before', () async {
      final byArray = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'reorder_accounts',
          arguments: '{"names":["现金","微信","支付宝","银行卡"]}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(byArray.mutatedLedger, isTrue);
      expect((await repo.listAccounts()).first.name, '现金');

      final byPosition = await registry.execute(
        call: const ChatToolCall(
          id: '2',
          name: 'reorder_accounts',
          arguments: '{"name":"银行卡","position":1}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(byPosition.mutatedLedger, isTrue);
      expect((await repo.listAccounts()).first.name, '银行卡');

      final byBefore = await registry.execute(
        call: const ChatToolCall(
          id: '3',
          name: 'reorder_accounts',
          arguments: '{"name":"微信","before":"银行卡"}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(byBefore.mutatedLedger, isTrue);
      expect((await repo.listAccounts()).first.name, '微信');
    });

    test('invalid account position does not change order', () async {
      final before = [for (final item in await repo.listAccounts()) item.name];
      final outcome = await registry.execute(
        call: const ChatToolCall(
          id: '1',
          name: 'reorder_accounts',
          arguments: '{"name":"现金","position":0}',
        ),
        enabledIds: registry.enabledIds({}),
      );
      expect(outcome.mutatedLedger, isFalse);
      expect([for (final item in await repo.listAccounts()) item.name], before);
    });

    test('disabled annual bill skill hides yearly summary tool', () async {
      final client = _ScriptedChatClient([
        const ChatCompletion(content: '先看看别的。'),
      ]);
      await _chat(
        repo: repo,
        client: client,
        skills: InMemoryChatSkillStore({'annual_bills'}),
      ).call(history: const [], question: '今年账单怎么样');
      expect(client.lastTools.map((item) => item.name), isNot(contains('query_annual_bills')));
      expect(client.lastTools.map((item) => item.name), contains('query_year_trend'));
    });

    test('disabled payment skill hides account tools', () async {
      final client = _ScriptedChatClient([
        const ChatCompletion(content: '先看看别的。'),
      ]);
      await _chat(
        repo: repo,
        client: client,
        skills: InMemoryChatSkillStore({'accounts'}),
      ).call(history: const [], question: '列出支付方式');
      expect(client.lastTools.map((item) => item.name), isNot(contains('list_accounts')));
      expect(client.lastTools.map((item) => item.name), contains('query_assets'));
    });
  });
}
