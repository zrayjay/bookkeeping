import 'dart:convert';

import 'package:bookkeeping/application/capture/capture_commands.dart';
import 'package:bookkeeping/application/chat/chat_commands.dart';
import 'package:bookkeeping/application/chat/chat_pending_executor.dart';
import 'package:bookkeeping/application/chat/ledger_chat_query.dart';
import 'package:bookkeeping/application/chat/skills/auto_backup_skill.dart';
import 'package:bookkeeping/application/chat/skills/category_budget_skill.dart';
import 'package:bookkeeping/application/chat/skills/chat_skill_registry.dart';
import 'package:bookkeeping/application/chat/skills/export_skill.dart';
import 'package:bookkeeping/application/chat/skills/import_history_skill.dart';
import 'package:bookkeeping/application/chat/skills/ledger_batch_skill.dart';
import 'package:bookkeeping/application/chat/skills/ledger_query_skill.dart';
import 'package:bookkeeping/application/chat/skills/chat_skill_plugin.dart';
import 'package:bookkeeping/application/chat/skills/recurring_skill.dart';
import 'package:bookkeeping/application/ledger/account_commands.dart';
import 'package:bookkeeping/application/ledger/category_budget_commands.dart';
import 'package:bookkeeping/application/ledger/category_commands.dart';
import 'package:bookkeeping/application/ledger/delete_transactions.dart';
import 'package:bookkeeping/application/ledger/export_ledger_csv.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/ledger/reaccount_transactions.dart';
import 'package:bookkeeping/application/ledger/recategorize_transactions.dart';
import 'package:bookkeeping/application/ledger/recurring_commands.dart';
import 'package:bookkeeping/application/ledger/search_transactions.dart';
import 'package:bookkeeping/application/ledger/undo_import_batch.dart';
import 'package:bookkeeping/application/migration/auto_backup_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/ports/capture_file_store.dart';
import 'package:bookkeeping/domain/capture/ports/text_recognizer.dart';
import 'package:bookkeeping/domain/chat/chat_history_codec.dart';
import 'package:bookkeeping/domain/chat/entities/chat_completion.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_skill.dart';
import 'package:bookkeeping/domain/chat/entities/chat_tool.dart';
import 'package:bookkeeping/domain/chat/entities/chat_turn.dart';
import 'package:bookkeeping/domain/chat/ports/model_chat_client.dart';
import 'package:bookkeeping/domain/ledger/entities/import_batch.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/entities/recurring_rule.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_auto_backup_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_local_backup_archive.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter_test/flutter_test.dart';

final _clock = FixedClock(DateTime(2026, 12, 28, 12));

LedgerTransaction _tx({
  required String id,
  required int fen,
  required DateTime at,
  String accountId = 'wechat',
  String? counterAccountId,
  String categoryId = 'food',
  String merchant = '面馆',
  TransactionType type = TransactionType.expense,
  DateTime? updatedAt,
  String? importBatchId,
}) {
  return LedgerTransaction(
    id: id,
    type: type,
    amount: Money.fromFen(fen),
    occurredAt: at,
    accountId: accountId,
    counterAccountId: counterAccountId,
    categoryId: categoryId,
    merchant: merchant,
    note: '',
    source: importBatchId == null ? EntrySource.manual : EntrySource.importFile,
    fingerprint: id,
    createdAt: at,
    updatedAt: updatedAt ?? at,
    importBatchId: importBatchId,
  );
}

Future<ChatSkillRegistry> _registry({
  required InMemoryLedgerRepository repo,
  InMemoryRecurringRuleRepository? rules,
  InMemoryCategoryBudgetStore? budgets,
  InMemoryAutoBackupStore? backupStore,
  InMemoryLocalBackupArchive? archive,
}) async {
  await repo.ensureSeeded();
  final recurring = rules ?? InMemoryRecurringRuleRepository();
  final budgetStore = budgets ?? InMemoryCategoryBudgetStore();
  final autoStore = backupStore ?? InMemoryAutoBackupStore();
  final localArchive = archive ?? InMemoryLocalBackupArchive();
  return ChatSkillRegistry([
    LedgerQuerySkill(LedgerChatQuery(repo, _clock)),
    RecurringSkill(
      rules: recurring,
      ledger: repo,
      saveRule: SaveRecurringRule(recurring, repo, _clock),
      listDue: ListDueRecurringBills(recurring, _clock),
      postDue: PostDueRecurringBills(recurring, repo, _clock),
      clock: _clock,
    ),
    CategoryBudgetSkill(repository: repo, store: budgetStore, clock: _clock),
    LedgerBatchSkill(repository: repo, search: SearchTransactions(repo), clock: _clock),
    ImportHistorySkill(
      listBatches: ListImportBatchSnapshots(repo),
      getBatch: GetImportBatchSnapshot(repo),
    ),
    ExportSkill(exporter: ExportLedgerCsv(repo), clock: _clock),
    AutoBackupSkill(
      store: autoStore,
      archive: localArchive,
      saveSettings: SaveAutoBackupSettings(autoStore),
      runBackup: RunAutoBackup(
        exporter: ExportLedgerBackup(
          repository: repo,
          budgetStore: InMemoryBudgetStore(),
          settingsStore: InMemoryModelSettingsStore(),
          clock: _clock,
        ),
        store: autoStore,
        archive: localArchive,
        clock: _clock,
      ),
    ),
  ]);
}

ChatPendingExecutor _executor({
  required InMemoryLedgerRepository repo,
  InMemoryRecurringRuleRepository? rules,
  InMemoryCategoryBudgetStore? budgets,
}) {
  final recurring = rules ?? InMemoryRecurringRuleRepository();
  final budgetStore = budgets ?? InMemoryCategoryBudgetStore();
  return ChatPendingExecutor(
    repository: repo,
    deleteTransaction: DeleteTransaction(repo),
    discardDraft: DiscardDraft(repo),
    deleteCategory: DeleteCategory(repo),
    deleteAccount: DeleteAccount(repo),
    budgetStore: InMemoryBudgetStore(),
    clock: _clock,
    deleteRecurring: DeleteRecurringRule(recurring),
    skipRecurring: SkipDueRecurringBill(recurring, _clock),
    saveCategoryBudget: SaveCategoryBudget(budgetStore, repo),
    recategorizeTransactions: RecategorizeTransactions(repo, _clock),
    reaccountTransactions: ReaccountTransactions(repo, _clock),
    deleteTransactions: DeleteTransactions(repo),
    undoImportBatch: UndoImportBatch(repo, _clock),
  );
}

Future<ChatToolOutcome> _run(
  ChatSkillRegistry registry,
  String name,
  String arguments,
) {
  return registry.execute(
    call: ChatToolCall(id: name, name: name, arguments: arguments),
    enabledIds: ChatSkillCatalog.allIds,
  );
}

class _ScriptedChatClient implements ModelChatClient {
  _ScriptedChatClient(this.script);

  final List<ChatCompletion> script;
  var index = 0;

  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    final completion = script[index];
    index += 1;
    return Success(completion);
  }
}

class _FakeRecognizer implements TextRecognizer {
  @override
  Future<Result<RecognizedText>> recognize(String imagePath) async {
    return const Success(RecognizedText(fullText: '', lines: []));
  }
}

class _FakeFileStore implements CaptureFileStore {
  @override
  Future<String> persistTempCopy(String sourcePath) async => sourcePath;

  @override
  Future<void> deleteIfExists(String path) async {}
}

void main() {
  test('query filters payment method, includes transfer counterparty, and rejects unknown names', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(_tx(id: 'wx', fen: 1850, at: DateTime(2026, 12, 22, 19)));
    await repo.saveTransaction(
      _tx(id: 'ali', fen: 3200, at: DateTime(2026, 12, 23, 12), accountId: 'alipay', merchant: '超市'),
    );
    await repo.saveTransaction(
      _tx(
        id: 'tr',
        fen: 5000,
        at: DateTime(2026, 12, 24, 9),
        accountId: 'cash',
        counterAccountId: 'wechat',
        type: TransactionType.transfer,
        merchant: '转入微信',
      ),
    );
    final registry = await _registry(repo: repo);

    final wechat = await _run(registry, 'query_ledger', '{"account":"微信"}');
    expect(wechat.query?.expense.fen, 1850);
    expect(wechat.query?.transactions.map((item) => item.id), containsAll(['wx', 'tr']));

    final listed = await _run(registry, 'list_transactions', '{"account":"支付宝"}');
    expect(listed.content, contains('ali'));
    expect(listed.content, isNot(contains('"id":"wx"')));

    final compared = await _run(registry, 'compare_ledger', '{"account":"微信"}');
    expect(compared.compare?.currentExpense.fen, 1850);

    expect((await _run(registry, 'query_ledger', '{"account":"花呗"}')).content, '没有找到支付方式 花呗');
    expect((await _run(registry, 'list_transactions', '{"account":"花呗"}')).content, '没有找到支付方式 花呗');
    expect((await _run(registry, 'compare_ledger', '{"account":"花呗"}')).content, '没有找到支付方式 花呗');
  });

  test('recurring skill covers save variants, catch-up post, skip confirm and ambiguous names', () async {
    final repo = InMemoryLedgerRepository();
    final rules = InMemoryRecurringRuleRepository();
    final registry = await _registry(repo: repo, rules: rules);
    final executor = _executor(repo: repo, rules: rules);

    expect(
      (await _run(registry, 'save_recurring_rule', '{"account":"现金","category":"居住","merchant":"房租"}')).content,
      '请提供周期账金额',
    );
    expect(
      (await _run(registry, 'save_recurring_rule', '{"amountYuan":"2500","category":"居住","merchant":"房租"}')).content,
      '请选择支付方式',
    );
    expect(
      (await _run(
        registry,
        'save_recurring_rule',
        '{"amountYuan":"2500","account":"现金","category":"工资","merchant":"房租"}',
      )).content,
      '请选择分类',
    );
    expect(
      (await _run(
        registry,
        'save_recurring_rule',
        '{"type":"refund","amountYuan":"10","account":"现金","category":"居住","merchant":"退款"}',
      )).content,
      '周期账不支持退款',
    );
    expect(
      (await _run(
        registry,
        'save_recurring_rule',
        '{"type":"transfer","amountYuan":"100","account":"现金","category":"其他","merchant":"转出"}',
      )).content,
      '转账需要选择不同的转入方式',
    );

    final created = await _run(
      registry,
      'save_recurring_rule',
      '{"amountYuan":"2500","account":"现金","category":"居住","merchant":"房租","frequency":"每月","startAt":"2026-11-28"}',
    );
    expect(created.mutatedLedger, isTrue);
    final rentId = (await rules.list()).single.id;

    final income = await _run(
      registry,
      'save_recurring_rule',
      '{"type":"income","amountYuan":"8000","account":"银行卡","category":"工资","merchant":"工资","frequency":"每月","startAt":"2026-12-28"}',
    );
    expect(income.content, contains('已新增周期账 工资'));

    final transfer = await _run(
      registry,
      'save_recurring_rule',
      '{"type":"transfer","amountYuan":"200","account":"现金","counterAccount":"微信","category":"其他","merchant":"备用金","startAt":"2026-12-28"}',
    );
    expect(transfer.content, contains('备用金'));

    final updated = await _run(
      registry,
      'save_recurring_rule',
      '{"id":"$rentId","amountYuan":"2600"}',
    );
    expect(updated.content, contains('已修改周期账 房租'));
    expect((await rules.find(rentId))!.amountFen, 260000);
    expect((await rules.find(rentId))!.accountId, 'cash');

    expect((await _run(registry, 'save_recurring_rule', '{"id":"missing","amountYuan":"1"}')).content, '周期账不存在');

    final due = await _run(registry, 'list_due_recurring', '{}');
    expect(due.content, contains('房租'));
    expect(due.content, contains('工资'));

    final postedRent = await _run(registry, 'post_recurring', '{"merchant":"房租"}');
    expect(postedRent.content, contains('已入账 2 笔周期账'));
    expect(await repo.listTransactions(), hasLength(2));

    final postedAgain = await _run(registry, 'post_recurring', '{"id":"$rentId"}');
    expect(postedAgain.content, contains('没有需要入账的周期账'));

    await _run(
      registry,
      'save_recurring_rule',
      '{"amountYuan":"18","account":"支付宝","category":"娱乐","merchant":"会员A","startAt":"2026-12-28"}',
    );
    await _run(
      registry,
      'save_recurring_rule',
      '{"amountYuan":"28","account":"支付宝","category":"娱乐","merchant":"会员B","startAt":"2026-12-28"}',
    );
    expect(
      (await _run(registry, 'delete_recurring', '{"merchant":"会员"}')).content,
      contains('多条'),
    );

    final future = await _run(
      registry,
      'save_recurring_rule',
      '{"amountYuan":"9","account":"微信","category":"娱乐","merchant":"未到期","startAt":"2027-01-15"}',
    );
    expect(future.mutatedLedger, isTrue);
    expect(
      (await _run(registry, 'skip_recurring', '{"merchant":"未到期"}')).content,
      contains('还没到'),
    );
    expect((await _run(registry, 'skip_recurring', '{"merchant":"未到期"}')).pending, isNull);

    final skip = await _run(registry, 'skip_recurring', '{"merchant":"会员A"}');
    expect(skip.pending?.kind, ChatPendingKind.skipRecurring);
    expect((await executor.confirm(skip.pending!)).isSuccess, isTrue);
    expect((await rules.list()).firstWhere((item) => item.merchant == '会员A').nextDueAt, DateTime(2027, 1, 28));

    final disabled = await _run(registry, 'set_recurring_enabled', '{"merchant":"工资","enabled":"false"}');
    expect(disabled.content, contains('已停用周期账 工资'));
    expect((await rules.list()).firstWhere((item) => item.merchant == '工资').enabled, isFalse);
    expect(
      (await _run(registry, 'set_recurring_enabled', '{"merchant":"工资"}')).content,
      '请说明要启用还是停用',
    );
    expect(
      (await _run(registry, 'skip_recurring', '{"merchant":"工资"}')).content,
      '周期账已停用',
    );
    expect((await _run(registry, 'skip_recurring', '{}')).content, '请指定周期账');

    final deleted = await _run(registry, 'delete_recurring', '{"merchant":"会员B"}');
    expect(deleted.pending?.kind, ChatPendingKind.deleteRecurring);
    expect((await executor.confirm(deleted.pending!)).isSuccess, isTrue);
    expect((await rules.list()).any((item) => item.merchant == '会员B'), isFalse);
  });

  test('category budget query rejects unknown or income categories and cancel needs confirm', () async {
    final repo = InMemoryLedgerRepository();
    final budgets = InMemoryCategoryBudgetStore();
    await repo.ensureSeeded();
    await repo.saveTransaction(_tx(id: 'food-1', fen: 1850, at: DateTime(2026, 12, 22, 19)));
    await repo.saveTransaction(
      _tx(
        id: 'food-refund',
        fen: 350,
        at: DateTime(2026, 12, 23, 10),
        type: TransactionType.refund,
        merchant: '面馆退款',
      ),
    );
    await budgets.save({'food': 1000});
    final registry = await _registry(repo: repo, budgets: budgets);
    final executor = _executor(repo: repo, budgets: budgets);

    final queried = await _run(registry, 'query_category_budgets', '{"category":"餐饮"}');
    expect(queried.content, contains('¥10.00'));
    expect(queried.content, contains('¥15.00'));
    expect(queried.content, contains('"overspent":true'));

    expect((await _run(registry, 'query_category_budgets', '{"category":"不存在"}')).content, contains('没有找到'));
    expect((await _run(registry, 'query_category_budgets', '{"category":"工资"}')).content, contains('没有找到'));
    expect((await _run(registry, 'query_category_budgets', '{"category":"购物"}')).content, '购物还没有设置预算');
    expect(
      (await _run(registry, 'set_category_budget', '{"category":"工资","amountYuan":"100"}')).content,
      '没有找到这个支出分类',
    );
    expect(
      (await _run(registry, 'set_category_budget', '{"category":"餐饮","amountYuan":"-1"}')).content,
      contains('预算'),
    );
    expect(
      (await _run(registry, 'set_category_budget', '{"category":"餐饮"}')).content,
      '请提供分类预算金额，取消请传 0',
    );

    final cancel = await _run(registry, 'set_category_budget', '{"category":"餐饮","amountYuan":"0"}');
    expect(cancel.pending?.kind, ChatPendingKind.setCategoryBudget);
    expect((await budgets.load())['food'], 1000);
    expect((await executor.confirm(cancel.pending!)).isSuccess, isTrue);
    expect((await budgets.load()).containsKey('food'), isFalse);
  });

  test('batch skill keeps target category separate from search filters and refuses unsafe empty deletes', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(_tx(id: 'tx-1', fen: 1850, at: DateTime(2026, 12, 22, 19)));
    await repo.saveTransaction(
      _tx(id: 'tx-2', fen: 900, at: DateTime(2026, 12, 23, 8), accountId: 'alipay', merchant: '早餐'),
    );
    await repo.saveTransaction(
      _tx(id: 'tx-old', fen: 700, at: DateTime(2026, 11, 2, 8), merchant: '旧面馆'),
    );
    await repo.saveTransaction(
      _tx(
        id: 'tx-income',
        fen: 800000,
        at: DateTime(2026, 12, 10, 9),
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '工资',
        type: TransactionType.income,
      ),
    );
    await repo.saveTransaction(
      _tx(
        id: 'tx-transfer',
        fen: 3000,
        at: DateTime(2026, 12, 11, 9),
        accountId: 'cash',
        counterAccountId: 'wechat',
        type: TransactionType.transfer,
        merchant: '取现',
      ),
    );
    final registry = await _registry(repo: repo);
    final executor = _executor(repo: repo);

    final searched = await _run(registry, 'search_ledger', '{"merchant":"面馆","period":"all"}');
    expect(searched.content, contains('tx-1'));
    expect(searched.content, contains('tx-old'));

    final yearSearch = await _run(registry, 'search_ledger', '{"merchant":"面馆","period":"year"}');
    expect(yearSearch.content, contains('tx-1'));
    expect(yearSearch.content, contains('tx-old'));

    final monthOnly = await _run(registry, 'search_ledger', '{"merchant":"面馆"}');
    expect(monthOnly.content, contains('tx-1'));
    expect(monthOnly.content, isNot(contains('tx-old')));

    expect((await _run(registry, 'search_ledger', '{"category":"没有这个"}')).content, '没有找到这个分类');
    expect((await _run(registry, 'search_ledger', '{"account":"花呗"}')).content, '没有找到这个支付方式');
    expect((await _run(registry, 'search_ledger', '{"minYuan":"abc"}')).content, contains('金额'));

    final recategorize = await _run(
      registry,
      'batch_recategorize',
      '{"merchant":"面馆","category":"购物"}',
    );
    expect(recategorize.pending?.kind, ChatPendingKind.batchRecategorize);
    expect(recategorize.pending?.payload['ids'], 'tx-1');
    expect((await repo.findTransaction('tx-1'))!.categoryId, 'food');
    expect((await executor.confirm(recategorize.pending!)).isSuccess, isTrue);
    expect((await repo.findTransaction('tx-1'))!.categoryId, 'shopping');

    final mixed = await _run(
      registry,
      'batch_recategorize',
      '{"ids":"tx-1,tx-income","category":"购物"}',
    );
    expect(mixed.pending?.kind, ChatPendingKind.batchRecategorize);
    final mixedConfirm = await executor.confirm(mixed.pending!);
    expect(mixedConfirm.isFailure, isTrue);
    expect(mixedConfirm.failure.message, '收入和支出要分开改');

    final reaccount = await _run(
      registry,
      'batch_reaccount',
      '{"merchant":"早餐","account":"微信"}',
    );
    expect(reaccount.pending?.kind, ChatPendingKind.batchReaccount);
    expect(reaccount.pending?.payload['ids'], 'tx-2');
    expect((await executor.confirm(reaccount.pending!)).isSuccess, isTrue);
    expect((await repo.findTransaction('tx-2'))!.accountId, 'wechat');

    final fromFilters = await _run(
      registry,
      'batch_recategorize',
      '{"fromCategory":"购物","fromAccount":"微信","category":"餐饮"}',
    );
    expect(fromFilters.pending?.payload['ids'], 'tx-1');

    expect(
      (await _run(registry, 'batch_recategorize', '{"category":"购物"}')).content,
      contains('请先指定'),
    );
    expect(
      (await _run(registry, 'batch_reaccount', '{"account":"微信"}')).content,
      contains('请先指定'),
    );
    expect(
      (await _run(registry, 'batch_delete', '{"period":"all"}')).content,
      contains('请先指定'),
    );

    final transferOnly = await _run(
      registry,
      'batch_reaccount',
      '{"ids":"tx-transfer","account":"支付宝"}',
    );
    expect(transferOnly.pending?.kind, ChatPendingKind.batchReaccount);
    final transferConfirm = await executor.confirm(transferOnly.pending!);
    expect(transferConfirm.isFailure, isTrue);
    expect(transferConfirm.failure.message, contains('转账'));

    expect(
      (await _run(registry, 'batch_delete', '{}')).content,
      contains('请先指定'),
    );
    expect(await repo.listTransactions(), hasLength(5));

    expect(
      (await _run(registry, 'batch_delete', '{"ids":"missing"}')).content,
      '选中的账单已经不在了',
    );

    final deleted = await _run(registry, 'batch_delete', '{"merchant":"早餐"}');
    expect(deleted.pending?.payload['ids'], 'tx-2');
    expect((await executor.confirm(deleted.pending!)).isSuccess, isTrue);
    expect(await repo.findTransaction('tx-2'), isNull);
  });

  test('posting one due date only books that occurrence', () async {
    final repo = InMemoryLedgerRepository();
    final rules = InMemoryRecurringRuleRepository();
    final registry = await _registry(repo: repo, rules: rules);
    await _run(
      registry,
      'save_recurring_rule',
      '{"amountYuan":"2500","account":"现金","category":"居住","merchant":"房租","frequency":"每月","startAt":"2026-11-28"}',
    );
    final postedOne = await _run(
      registry,
      'post_recurring',
      '{"merchant":"房租","dueAt":"2026-11-28"}',
    );
    expect(postedOne.content, contains('已入账 1 笔周期账'));
    expect(await repo.listTransactions(), hasLength(1));
    expect((await rules.list()).single.nextDueAt, DateTime(2026, 12, 28));
  });

  test('batch skill refuses more than 50 matches', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    for (var i = 0; i < 51; i++) {
      await repo.saveTransaction(
        _tx(id: 'bulk-$i', fen: 100, at: DateTime(2026, 12, 1, 8, i), merchant: '批量$i'),
      );
    }
    final registry = await _registry(repo: repo);
    final searched = await _run(registry, 'search_ledger', '{"keyword":"批量"}');
    expect(searched.content, contains('"count":51'));
    expect(
      (await _run(registry, 'batch_delete', '{"keyword":"批量"}')).content,
      contains('一次最多整理 50 笔'),
    );
  });

  test('import history finds by file name, keeps modified bills, and rejects repeats', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final created = DateTime(2026, 12, 20, 9);
    await repo.commitImportedBatch(
      batch: ImportBatch(
        id: 'batch-1',
        sourceLabel: '微信',
        fileName: '微信账单.csv',
        importedCount: 2,
        skippedCount: 0,
        createdAt: created,
      ),
      transactions: [
        _tx(id: 'imp-1', fen: 1200, at: created, merchant: '导入面馆', importBatchId: 'batch-1'),
        _tx(
          id: 'imp-2',
          fen: 800,
          at: created.add(const Duration(minutes: 1)),
          merchant: '导入超市',
          importBatchId: 'batch-1',
          updatedAt: created.add(const Duration(minutes: 2)),
        ),
      ],
    );
    await repo.commitImportedBatch(
      batch: ImportBatch(
        id: 'batch-2',
        sourceLabel: '支付宝',
        fileName: '支付宝账单.csv',
        importedCount: 1,
        skippedCount: 0,
        createdAt: created.add(const Duration(hours: 1)),
      ),
      transactions: [
        _tx(
          id: 'imp-3',
          fen: 500,
          at: created.add(const Duration(hours: 1)),
          accountId: 'alipay',
          merchant: '导入地铁',
          importBatchId: 'batch-2',
        ),
      ],
    );
    final registry = await _registry(repo: repo);
    final executor = _executor(repo: repo);

    final listed = await _run(registry, 'list_import_batches', '{}');
    expect(listed.content, contains('微信账单.csv'));
    expect(listed.content, contains('partiallyEdited'));

    expect((await _run(registry, 'undo_import_batch', '{}')).content, '请指定导入记录');
    expect((await _run(registry, 'undo_import_batch', '{"fileName":"账单"}')).content, contains('多条'));

    final asked = await _run(registry, 'undo_import_batch', '{"fileName":"微信账单.csv"}');
    expect(asked.pending?.kind, ChatPendingKind.undoImport);
    expect(asked.pending?.payload['includeModified'], 'false');
    expect((await executor.confirm(asked.pending!)).isSuccess, isTrue);
    expect(await repo.findTransaction('imp-1'), isNull);
    expect(await repo.findTransaction('imp-2'), isNotNull);

    expect(
      (await _run(registry, 'undo_import_batch', '{"id":"batch-1"}')).content,
      contains('都已修改'),
    );

    final force = await _run(
      registry,
      'undo_import_batch',
      '{"id":"batch-1","includeModified":"true"}',
    );
    expect(force.pending?.payload['includeModified'], 'true');
    expect((await executor.confirm(force.pending!)).isSuccess, isTrue);
    expect(await repo.findTransaction('imp-2'), isNull);

    expect(
      (await _run(registry, 'undo_import_batch', '{"id":"batch-1"}')).content,
      '这次导入已经撤销过了',
    );
  });

  test('export and auto backup cover empty ledger, invalid interval, disable and history codec', () async {
    final repo = InMemoryLedgerRepository();
    final backupStore = InMemoryAutoBackupStore();
    final archive = InMemoryLocalBackupArchive();
    final registry = await _registry(repo: repo, backupStore: backupStore, archive: archive);

    final exported = await _run(registry, 'export_ledger_csv', '{}');
    expect(exported.export?.bytes.take(3), [0xEF, 0xBB, 0xBF]);
    final encoded = ChatHistoryCodec.encode([
      ChatMessage(
        role: ChatRole.assistant,
        content: '已导出',
        turn: ChatTurn(reply: '已导出', export: exported.export, usedTools: const ['export_ledger_csv']),
      ),
    ]);
    expect(encoded.single.toString(), isNot(contains('bytes')));

    expect((await _run(registry, 'query_auto_backup', '{}')).content, contains('"enabled":false'));
    expect(
      (await _run(registry, 'save_auto_backup_settings', '{"intervalDays":0}')).content,
      '备份间隔需要在 1 到 30 天之间',
    );
    expect(
      (await _run(registry, 'save_auto_backup_settings', '{"intervalDays":31}')).content,
      '备份间隔需要在 1 到 30 天之间',
    );

    await _run(registry, 'save_auto_backup_settings', '{"enabled":"开启","intervalDays":3}');
    expect((await backupStore.load()).enabled, isTrue);
    expect((await backupStore.load()).intervalDays, 3);

    final backed = await _run(registry, 'run_auto_backup', '{}');
    expect(backed.mutatedSettings, isTrue);
    expect(await archive.list(), hasLength(1));
    expect((await _run(registry, 'query_auto_backup', '{}')).content, contains('fileName'));

    await _run(registry, 'save_auto_backup_settings', '{"enabled":"关闭"}');
    expect((await backupStore.load()).enabled, isFalse);
    expect((await backupStore.load()).intervalDays, 3);
  });

  test('chat turn keeps export payload and pending confirmation still required for new writes', () async {
    final repo = InMemoryLedgerRepository();
    final rules = InMemoryRecurringRuleRepository();
    await repo.ensureSeeded();
    await SaveRecurringRule(rules, repo, _clock).call(
      SaveRecurringRuleCommand(
        type: TransactionType.expense,
        amountYuan: '18',
        accountId: 'alipay',
        categoryId: 'fun',
        merchant: '会员',
        note: '',
        frequency: RecurringFrequency.monthly,
        startAt: DateTime(2026, 12, 28),
      ),
    );
    final registry = await _registry(repo: repo, rules: rules);
    final chat = ChatWithLedger(
      repository: repo,
      settingsStore: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://example.com/v1',
          apiKey: 'test-key',
          model: 'demo-model',
        ),
      ),
      chatClient: _ScriptedChatClient([
        const ChatCompletion(
          content: '',
          toolCalls: [
            ChatToolCall(id: 'c1', name: 'export_ledger_csv', arguments: '{}'),
          ],
        ),
        const ChatCompletion(content: '流水已经导出。'),
      ]),
      registry: registry,
      skillStore: InMemoryChatSkillStore(),
      ingestCapture: IngestCapture(
        repository: repo,
        recognizer: _FakeRecognizer(),
        fileStore: _FakeFileStore(),
        clock: _clock,
      ),
      pendingExecutor: _executor(repo: repo, rules: rules),
      clock: _clock,
    );

    final exported = await chat.call(history: const [], question: '导出流水');
    expect(exported.requireValue.export?.fileName, '记账流水-20261228.csv');
    expect(exported.requireValue.export?.bytes.take(3), [0xEF, 0xBB, 0xBF]);

    final pendingChat = ChatWithLedger(
      repository: repo,
      settingsStore: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://example.com/v1',
          apiKey: 'test-key',
          model: 'demo-model',
        ),
      ),
      chatClient: _ScriptedChatClient([
        const ChatCompletion(
          content: '',
          toolCalls: [
            ChatToolCall(id: 'c2', name: 'delete_recurring', arguments: '{"merchant":"会员"}'),
          ],
        ),
        const ChatCompletion(content: '删除前需要你确认。'),
      ]),
      registry: registry,
      skillStore: InMemoryChatSkillStore(),
      ingestCapture: IngestCapture(
        repository: repo,
        recognizer: _FakeRecognizer(),
        fileStore: _FakeFileStore(),
        clock: _clock,
      ),
      pendingExecutor: _executor(repo: repo, rules: rules),
      clock: _clock,
    );
    final asked = await pendingChat.call(history: const [], question: '删除会员周期账');
    expect(asked.requireValue.pending?.kind, ChatPendingKind.deleteRecurring);
    expect(await rules.list(), hasLength(1));
    expect((await pendingChat.confirmPending(asked.requireValue.pending!)).isSuccess, isTrue);
    expect(await rules.list(), isEmpty);

    final history = InMemoryChatHistoryStore();
    await history.save([
      ChatMessage(role: ChatRole.assistant, content: exported.requireValue.reply, turn: exported.requireValue),
    ]);
    expect((await history.load()).single.turn?.export, isNull);
  });

  test('unwired pending executor refuses new confirmation kinds', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final executor = ChatPendingExecutor(
      repository: repo,
      deleteTransaction: DeleteTransaction(repo),
      discardDraft: DiscardDraft(repo),
      deleteCategory: DeleteCategory(repo),
      deleteAccount: DeleteAccount(repo),
      budgetStore: InMemoryBudgetStore(),
      clock: _clock,
    );
    final refused = await executor.confirm(
      const ChatPendingAction(
        kind: ChatPendingKind.deleteRecurring,
        title: '确认删除这条周期账？',
        detail: '房租',
        payload: {'id': 'x'},
      ),
    );
    expect(refused.failure.message, '周期账技能不可用');
  });

  test('remaining skill edges cover posting, search today, income recategorize and pending codec', () async {
    final repo = InMemoryLedgerRepository();
    final rules = InMemoryRecurringRuleRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(_tx(id: 'today-1', fen: 500, at: DateTime(2026, 12, 28, 8), merchant: '今日面'));
    await repo.saveTransaction(_tx(id: 'yday-1', fen: 600, at: DateTime(2026, 12, 27, 8), merchant: '昨日面'));
    await repo.saveTransaction(
      _tx(
        id: 'income-1',
        fen: 10000,
        at: DateTime(2026, 12, 20, 9),
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '兼职',
        type: TransactionType.income,
      ),
    );
    final registry = await _registry(repo: repo, rules: rules);
    final executor = _executor(repo: repo, rules: rules);

    expect(
      (await _run(
        registry,
        'save_recurring_rule',
        '{"amountYuan":"10","account":"现金","category":"居住","merchant":"间隔","interval":0}',
      )).content,
      contains('间隔'),
    );
    expect(
      (await _run(
        registry,
        'save_recurring_rule',
        '{"amountYuan":"abc","account":"现金","category":"居住","merchant":"坏金额"}',
      )).content,
      contains('金额'),
    );

    await _run(
      registry,
      'save_recurring_rule',
      '{"amountYuan":"2500","account":"现金","category":"居住","merchant":"房租","startAt":"2026-12-28"}',
    );
    await _run(
      registry,
      'save_recurring_rule',
      '{"type":"income","amountYuan":"8000","account":"银行卡","category":"工资","merchant":"工资","startAt":"2026-12-28"}',
    );
    final postedAll = await _run(registry, 'post_recurring', '{}');
    expect(postedAll.content, contains('已入账 2 笔周期账'));

    await _run(registry, 'set_recurring_enabled', '{"merchant":"房租","enabled":"false"}');
    expect(
      (await _run(registry, 'post_recurring', '{"merchant":"房租"}')).content,
      '周期账已停用',
    );
    expect(
      (await _run(registry, 'skip_recurring', '{"merchant":"工资","dueAt":"2026-11-28"}')).content,
      '只能跳过当前到期的一期',
    );
    expect((await _run(registry, 'list_recurring_rules', '{}')).content, contains('房租'));

    final today = await _run(registry, 'search_ledger', '{"merchant":"面","period":"today"}');
    expect(today.content, contains('today-1'));
    expect(today.content, isNot(contains('yday-1')));

    final incomeMove = await _run(
      registry,
      'batch_recategorize',
      '{"ids":"income-1","category":"工资"}',
    );
    expect(incomeMove.pending?.kind, ChatPendingKind.batchRecategorize);
    expect((await executor.confirm(incomeMove.pending!)).isSuccess, isTrue);

    final wrongType = await _run(
      registry,
      'batch_recategorize',
      '{"ids":"today-1","category":"工资"}',
    );
    final wrongConfirm = await executor.confirm(wrongType.pending!);
    expect(wrongConfirm.isFailure, isTrue);
    expect(wrongConfirm.failure.message, '分类和收支类型不一致');

    expect((await _run(registry, 'undo_import_batch', '{"id":"missing"}')).content, '没有找到这次导入');
    expect((await _run(registry, 'query_category_budgets', '{}')).content, contains('"count":0'));

    final encoded = ChatHistoryCodec.encode([
      ChatMessage(
        role: ChatRole.assistant,
        content: '待确认',
        turn: const ChatTurn(
          reply: '待确认',
          pending: ChatPendingAction(
            kind: ChatPendingKind.batchDelete,
            title: '确认批量删除账单？',
            detail: '将删除 1 笔账单',
            payload: {'ids': 'today-1'},
          ),
        ),
      ),
    ]);
    expect(ChatHistoryCodec.decode(encoded).single.turn?.pending?.kind, ChatPendingKind.batchDelete);

    await repo.saveTransaction(_tx(id: 'csv-1', fen: 1850, at: DateTime(2026, 12, 22, 19)));
    final exported = await _run(registry, 'export_ledger_csv', '{}');
    expect(utf8.decode(exported.export!.bytes), contains('面馆'));
  });
}
