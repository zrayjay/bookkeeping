import 'package:bookkeeping/application/chat/chat_pending_executor.dart';
import 'package:bookkeeping/application/chat/ledger_chat_query.dart';
import 'package:bookkeeping/application/chat/skills/auto_backup_skill.dart';
import 'package:bookkeeping/application/chat/skills/category_budget_skill.dart';
import 'package:bookkeeping/application/chat/skills/chat_skill_registry.dart';
import 'package:bookkeeping/application/chat/skills/export_skill.dart';
import 'package:bookkeeping/application/chat/skills/import_history_skill.dart';
import 'package:bookkeeping/application/chat/skills/ledger_batch_skill.dart';
import 'package:bookkeeping/application/chat/skills/ledger_query_skill.dart';
import 'package:bookkeeping/application/chat/skills/recurring_skill.dart';
import 'package:bookkeeping/application/capture/capture_commands.dart';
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
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/chat/entities/chat_action.dart';
import 'package:bookkeeping/domain/chat/entities/chat_skill.dart';
import 'package:bookkeeping/domain/chat/entities/chat_tool.dart';
import 'package:bookkeeping/domain/chat/entities/chat_turn.dart';
import 'package:bookkeeping/domain/ledger/entities/import_batch.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_auto_backup_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_local_backup_archive.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final clock = FixedClock(DateTime(2026, 12, 28, 12));

  Future<ChatSkillRegistry> registryFor({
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
      LedgerQuerySkill(LedgerChatQuery(repo, clock)),
      RecurringSkill(
        rules: recurring,
        ledger: repo,
        saveRule: SaveRecurringRule(recurring, repo, clock),
        listDue: ListDueRecurringBills(recurring, clock),
        postDue: PostDueRecurringBills(recurring, repo, clock),
        clock: clock,
      ),
      CategoryBudgetSkill(repository: repo, store: budgetStore, clock: clock),
      LedgerBatchSkill(repository: repo, search: SearchTransactions(repo), clock: clock),
      ImportHistorySkill(
        listBatches: ListImportBatchSnapshots(repo),
        getBatch: GetImportBatchSnapshot(repo),
      ),
      ExportSkill(exporter: ExportLedgerCsv(repo), clock: clock),
      AutoBackupSkill(
        store: autoStore,
        archive: localArchive,
        saveSettings: SaveAutoBackupSettings(autoStore),
        runBackup: RunAutoBackup(
          exporter: ExportLedgerBackup(
            repository: repo,
            budgetStore: InMemoryBudgetStore(),
            settingsStore: InMemoryModelSettingsStore(),
            clock: clock,
          ),
          store: autoStore,
          archive: localArchive,
          clock: clock,
        ),
      ),
    ]);
  }

  ChatPendingExecutor executorFor({
    required InMemoryLedgerRepository repo,
    required InMemoryRecurringRuleRepository rules,
    required InMemoryCategoryBudgetStore budgets,
  }) {
    return ChatPendingExecutor(
      repository: repo,
      deleteTransaction: DeleteTransaction(repo),
      discardDraft: DiscardDraft(repo),
      deleteCategory: DeleteCategory(repo),
      deleteAccount: DeleteAccount(repo),
      budgetStore: InMemoryBudgetStore(),
      clock: clock,
      deleteRecurring: DeleteRecurringRule(rules),
      skipRecurring: SkipDueRecurringBill(rules, clock),
      saveCategoryBudget: SaveCategoryBudget(budgets, repo),
      recategorizeTransactions: RecategorizeTransactions(repo, clock),
      reaccountTransactions: ReaccountTransactions(repo, clock),
      deleteTransactions: DeleteTransactions(repo),
      undoImportBatch: UndoImportBatch(repo, clock),
    );
  }

  test('catalog includes the newly added skills in order', () {
    expect(
      ChatSkillCatalog.all.map((item) => item.id).toList(),
      [
        'ledger_query',
        'ledger_record',
        'assets',
        'accounts',
        'budget',
        'catalog',
        'analysis',
        'annual_bills',
        'inbox',
        'image_record',
        'faqs',
        'assistant',
        'recurring',
        'category_budget',
        'ledger_batch',
        'import_history',
        'export_csv',
        'auto_backup',
      ],
    );
  });

  test('ledger query can filter by payment method and rejects unknown names', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-wechat',
        type: TransactionType.expense,
        amount: const Money.fromFen(1850),
        occurredAt: DateTime(2026, 12, 22, 19),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-wechat',
        createdAt: DateTime(2026, 12, 22, 19),
        updatedAt: DateTime(2026, 12, 22, 19),
      ),
    );
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-alipay',
        type: TransactionType.expense,
        amount: const Money.fromFen(3200),
        occurredAt: DateTime(2026, 12, 23, 12),
        accountId: 'alipay',
        categoryId: 'food',
        merchant: '超市',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-alipay',
        createdAt: DateTime(2026, 12, 23, 12),
        updatedAt: DateTime(2026, 12, 23, 12),
      ),
    );
    final query = LedgerChatQuery(repo, clock);
    final matched = await query.match(const ChatQuerySpec(account: '微信'));
    expect(matched.map((item) => item.id), ['tx-wechat']);
    expect(await query.accountError(const ChatQuerySpec(account: '花呗')), '没有找到支付方式 花呗');

    final registry = await registryFor(repo: repo);
    final unknown = await registry.execute(
      call: const ChatToolCall(id: 'q1', name: 'query_ledger', arguments: '{"account":"花呗"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(unknown.content, '没有找到支付方式 花呗');
    final wechat = await registry.execute(
      call: const ChatToolCall(id: 'q2', name: 'query_ledger', arguments: '{"account":"微信"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(wechat.query?.expense.fen, 1850);
    expect(wechat.query?.title, contains('微信'));
  });

  test('recurring skill saves immediately and asks before delete or skip', () async {
    final repo = InMemoryLedgerRepository();
    final rules = InMemoryRecurringRuleRepository();
    final registry = await registryFor(repo: repo, rules: rules);
    final saved = await registry.execute(
      call: const ChatToolCall(
        id: 'r1',
        name: 'save_recurring_rule',
        arguments:
            '{"amountYuan":"2500","account":"现金","category":"居住","merchant":"房租","frequency":"每月","startAt":"2026-12-28"}',
      ),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(saved.mutatedLedger, isTrue);
    expect(await rules.list(), hasLength(1));

    final listed = await registry.execute(
      call: const ChatToolCall(id: 'r2', name: 'list_due_recurring', arguments: '{}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(listed.content, contains('房租'));

    final skip = await registry.execute(
      call: const ChatToolCall(id: 'r3', name: 'skip_recurring', arguments: '{"merchant":"房租"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(skip.pending?.kind, ChatPendingKind.skipRecurring);
    expect((await rules.list()).first.nextDueAt, DateTime(2026, 12, 28));

    final deleted = await registry.execute(
      call: const ChatToolCall(id: 'r4', name: 'delete_recurring', arguments: '{"merchant":"房租"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(deleted.pending?.kind, ChatPendingKind.deleteRecurring);
    expect(await rules.list(), hasLength(1));

    final confirmed = await executorFor(
      repo: repo,
      rules: rules,
      budgets: InMemoryCategoryBudgetStore(),
    ).confirm(deleted.pending!);
    expect(confirmed.isSuccess, isTrue);
    expect(await rules.list(), isEmpty);
  });

  test('category budget query uses local totals and set requires confirmation', () async {
    final repo = InMemoryLedgerRepository();
    final budgets = InMemoryCategoryBudgetStore();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-food',
        type: TransactionType.expense,
        amount: const Money.fromFen(1850),
        occurredAt: DateTime(2026, 12, 22, 19),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-food',
        createdAt: DateTime(2026, 12, 22, 19),
        updatedAt: DateTime(2026, 12, 22, 19),
      ),
    );
    await budgets.save({'food': 50000});
    final registry = await registryFor(repo: repo, budgets: budgets);
    final queried = await registry.execute(
      call: const ChatToolCall(id: 'b1', name: 'query_category_budgets', arguments: '{"category":"餐饮"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(queried.content, contains('¥500.00'));
    expect(queried.content, contains('¥18.50'));

    final asked = await registry.execute(
      call: const ChatToolCall(
        id: 'b2',
        name: 'set_category_budget',
        arguments: '{"category":"餐饮","amountYuan":"800"}',
      ),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(asked.pending?.kind, ChatPendingKind.setCategoryBudget);
    expect((await budgets.load())['food'], 50000);

    final confirmed = await executorFor(
      repo: repo,
      rules: InMemoryRecurringRuleRepository(),
      budgets: budgets,
    ).confirm(asked.pending!);
    expect(confirmed.isSuccess, isTrue);
    expect((await budgets.load())['food'], 80000);
  });

  test('batch skill searches then asks before recategorize or delete', () async {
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
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-2',
        type: TransactionType.expense,
        amount: const Money.fromFen(900),
        occurredAt: DateTime(2026, 12, 23, 8),
        accountId: 'alipay',
        categoryId: 'food',
        merchant: '早餐',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'tx-2',
        createdAt: DateTime(2026, 12, 23, 8),
        updatedAt: DateTime(2026, 12, 23, 8),
      ),
    );
    final registry = await registryFor(repo: repo);
    final searched = await registry.execute(
      call: const ChatToolCall(id: 's1', name: 'search_ledger', arguments: '{"category":"餐饮"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(searched.content, contains('tx-1'));
    expect(searched.content, contains('tx-2'));

    final recategorize = await registry.execute(
      call: const ChatToolCall(
        id: 's2',
        name: 'batch_recategorize',
        arguments: '{"ids":"tx-1,tx-2","category":"购物"}',
      ),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(recategorize.pending?.kind, ChatPendingKind.batchRecategorize);
    expect((await repo.findTransaction('tx-1'))!.categoryId, 'food');

    final executor = executorFor(
      repo: repo,
      rules: InMemoryRecurringRuleRepository(),
      budgets: InMemoryCategoryBudgetStore(),
    );
    expect((await executor.confirm(recategorize.pending!)).isSuccess, isTrue);
    expect((await repo.findTransaction('tx-1'))!.categoryId, 'shopping');

    final deleted = await registry.execute(
      call: const ChatToolCall(id: 's3', name: 'batch_delete', arguments: '{"ids":"tx-1,tx-2"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(deleted.pending?.kind, ChatPendingKind.batchDelete);
    expect(await repo.listTransactions(), hasLength(2));
    expect((await executor.confirm(deleted.pending!)).isSuccess, isTrue);
    expect(await repo.listTransactions(), isEmpty);
  });

  test('import history lists batches and undo requires confirmation', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final created = DateTime(2026, 12, 20, 9);
    await repo.commitImportedBatch(
      batch: ImportBatch(
        id: 'batch-1',
        sourceLabel: '微信',
        fileName: '微信账单.csv',
        importedCount: 1,
        skippedCount: 0,
        createdAt: created,
      ),
      transactions: [
        LedgerTransaction(
          id: 'imp-1',
          type: TransactionType.expense,
          amount: const Money.fromFen(1200),
          occurredAt: created,
          accountId: 'wechat',
          categoryId: 'food',
          merchant: '导入面馆',
          note: '',
          source: EntrySource.importFile,
          fingerprint: 'imp-1',
          createdAt: created,
          updatedAt: created,
          importBatchId: 'batch-1',
        ),
      ],
    );
    final registry = await registryFor(repo: repo);
    final listed = await registry.execute(
      call: const ChatToolCall(id: 'i1', name: 'list_import_batches', arguments: '{}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(listed.content, contains('微信账单.csv'));

    final asked = await registry.execute(
      call: const ChatToolCall(id: 'i2', name: 'undo_import_batch', arguments: '{"id":"batch-1"}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(asked.pending?.kind, ChatPendingKind.undoImport);
    expect(await repo.listTransactions(), hasLength(1));

    final confirmed = await executorFor(
      repo: repo,
      rules: InMemoryRecurringRuleRepository(),
      budgets: InMemoryCategoryBudgetStore(),
    ).confirm(asked.pending!);
    expect(confirmed.isSuccess, isTrue);
    expect(await repo.listTransactions(), isEmpty);
  });

  test('export skill returns csv bytes and auto backup writes a local file', () async {
    final repo = InMemoryLedgerRepository();
    final backupStore = InMemoryAutoBackupStore();
    final archive = InMemoryLocalBackupArchive();
    final registry = await registryFor(
      repo: repo,
      backupStore: backupStore,
      archive: archive,
    );
    final exported = await registry.execute(
      call: const ChatToolCall(id: 'e1', name: 'export_ledger_csv', arguments: '{}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(exported.export?.fileName, '记账流水-20261228.csv');
    expect(exported.export?.bytes.take(3), [0xEF, 0xBB, 0xBF]);

    final saved = await registry.execute(
      call: const ChatToolCall(
        id: 'e2',
        name: 'save_auto_backup_settings',
        arguments: '{"enabled":"true","intervalDays":7}',
      ),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(saved.mutatedSettings, isTrue);
    expect((await backupStore.load()).enabled, isTrue);

    final backed = await registry.execute(
      call: const ChatToolCall(id: 'e3', name: 'run_auto_backup', arguments: '{}'),
      enabledIds: ChatSkillCatalog.allIds,
    );
    expect(backed.content, contains('已备份到本机'));
    expect(await archive.list(), hasLength(1));
  });

  test('disabled added skills cannot run their tools', () async {
    final repo = InMemoryLedgerRepository();
    final registry = await registryFor(repo: repo);
    final blocked = await registry.execute(
      call: const ChatToolCall(id: 'd1', name: 'list_recurring_rules', arguments: '{}'),
      enabledIds: {'ledger_query'},
    );
    expect(blocked.content, contains('技能已关闭'));
  });
}
