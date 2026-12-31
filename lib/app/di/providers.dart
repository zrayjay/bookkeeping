import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/capture/capture_batch.dart';
import '../../application/capture/capture_commands.dart';
import '../../application/chat/assistant_profile_commands.dart';
import '../../application/chat/chat_commands.dart';
import '../../application/chat/chat_faq_commands.dart';
import '../../application/chat/chat_pending_executor.dart';
import '../../application/chat/ledger_chat_query.dart';
import '../../application/chat/ledger_chat_analysis.dart';
import '../../application/chat/skills/account_skill.dart';
import '../../application/chat/skills/analysis_skill.dart';
import '../../application/chat/skills/annual_bill_skill.dart';
import '../../application/chat/skills/assistant_skill.dart';
import '../../application/chat/skills/asset_skill.dart';
import '../../application/chat/skills/auto_backup_skill.dart';
import '../../application/chat/skills/budget_skill.dart';
import '../../application/chat/skills/catalog_skill.dart';
import '../../application/chat/skills/category_budget_skill.dart';
import '../../application/chat/skills/chat_skill_registry.dart';
import '../../application/chat/skills/export_skill.dart';
import '../../application/chat/skills/faq_skill.dart';
import '../../application/chat/skills/image_record_skill.dart';
import '../../application/chat/skills/import_history_skill.dart';
import '../../application/chat/skills/inbox_skill.dart';
import '../../application/chat/skills/ledger_batch_skill.dart';
import '../../application/chat/skills/ledger_query_skill.dart';
import '../../application/chat/skills/ledger_record_skill.dart';
import '../../application/chat/skills/recurring_skill.dart';
import '../../application/ledger/account_commands.dart';
import '../../application/ledger/category_commands.dart';
import '../../application/ledger/import_commands.dart';
import '../../application/ledger/delete_transactions.dart';
import '../../application/ledger/reaccount_transactions.dart';
import '../../application/ledger/recategorize_transactions.dart';
import '../../application/ledger/search_transactions.dart';
import '../../application/ledger/undo_import_batch.dart';
import '../../application/ledger/category_budget_commands.dart';
import '../../application/ledger/export_ledger_csv.dart';
import '../../application/ledger/ledger_commands.dart';
import '../../application/ledger/recurring_commands.dart';
import '../../application/migration/auto_backup_commands.dart';
import '../../application/migration/migration_commands.dart';
import '../../application/update/update_commands.dart';
import '../../core/logging/app_log.dart';
import '../../core/logging/log_entry.dart';
import '../../core/time/clock.dart';
import '../../domain/logging/app_log_store.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_summary.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/entities/monthly_report.dart';
import '../../domain/ledger/entities/period_bill.dart';
import '../../domain/ledger/services/monthly_report_calculator.dart';
import '../../domain/ledger/services/period_bill_calculator.dart';
import '../../domain/ledger/import/import_file_picker.dart';
import '../../domain/capture/ports/incoming_capture_source.dart';
import '../../domain/ledger/entities/category_budget.dart';
import '../../domain/ledger/entities/recurring_rule.dart';
import '../../domain/ledger/ports/category_budget_store.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/repositories/recurring_rule_repository.dart';
import '../../domain/ledger/services/category_budget_calculator.dart';
import '../../domain/migration/auto_backup.dart';
import '../../domain/migration/ledger_backup.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/ports/bill_model_recognizer.dart';
import '../../domain/capture/ports/model_catalog.dart';
import '../../domain/capture/ports/model_catalog_cache.dart';
import '../../domain/capture/ports/model_settings_store.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/entities/chat_skill.dart';
import '../../domain/chat/entities/chat_faq.dart';
import '../../domain/chat/ports/assistant_profile_store.dart';
import '../../domain/chat/ports/chat_faq_store.dart';
import '../../domain/chat/ports/chat_history_store.dart';
import '../../domain/chat/ports/chat_skill_store.dart';
import '../../domain/chat/ports/model_chat_client.dart';
import '../../domain/update/ports/release_catalog.dart';
import '../../domain/update/ports/update_installer.dart';
import '../../domain/settings/ports/privacy_settings_store.dart';
import '../../domain/capture/policies/model_endpoint_policy.dart';
import '../../domain/platform/ports/platform_capabilities.dart';
import '../../infrastructure/capture/device_incoming_capture_source.dart';
import '../../infrastructure/files/local_capture_file_store.dart';
import '../../infrastructure/migration/device_local_backup_archive.dart';
import '../../infrastructure/persistence/sqlite_recurring_rule_repository.dart';
import '../../infrastructure/platform/device_platform_capabilities.dart';
import '../../infrastructure/settings/device_auto_backup_store.dart';
import '../../infrastructure/settings/device_category_budget_store.dart';
import '../../infrastructure/settings/platform_aware_model_settings_store.dart';
import '../../infrastructure/import/device_import_file_picker.dart';
import '../../infrastructure/migration/device_backup_file_picker.dart';
import '../../infrastructure/model/openai_compatible_bill_recognizer.dart';
import '../../infrastructure/model/openai_compatible_chat_client.dart';
import '../../infrastructure/model/openai_compatible_model_catalog.dart';
import '../../infrastructure/ocr/mlkit_text_recognizer.dart';
import '../../infrastructure/persistence/app_database.dart';
import '../../infrastructure/persistence/sqlite_ledger_repository.dart';
import '../../infrastructure/settings/budget_store.dart';
import '../../infrastructure/settings/device_chat_history_store.dart';
import '../../infrastructure/settings/device_assistant_profile_store.dart';
import '../../infrastructure/settings/device_chat_faq_store.dart';
import '../../infrastructure/settings/device_chat_skill_store.dart';
import '../../infrastructure/settings/device_model_catalog_cache.dart';
import '../../infrastructure/settings/device_model_settings_store.dart';
import '../../infrastructure/settings/device_privacy_settings_store.dart';
import '../../infrastructure/update/device_update_installer.dart';
import '../../infrastructure/update/github_release_catalog.dart';
import '../widgets/app_widgets.dart';

final clockProvider = Provider<Clock>((ref) => const SystemClock());

final privacySettingsStoreProvider = Provider<PrivacySettingsStore>((ref) {
  return DevicePrivacySettingsStore();
});

final privacyHiddenProvider = NotifierProvider<PrivacyHidden, bool>(
  PrivacyHidden.new,
);

class PrivacyHidden extends Notifier<bool> {
  @override
  bool build() {
    Future<void>(() async {
      try {
        state = await ref.read(privacySettingsStoreProvider).loadHidden();
      } catch (_) {
        state = false;
      }
    });
    return false;
  }

  Future<void> toggle() => setHidden(!state);

  Future<void> setHidden(bool hidden) async {
    if (state == hidden) return;
    state = hidden;
    try {
      await ref.read(privacySettingsStoreProvider).saveHidden(hidden);
    } catch (_) {}
  }
}

final appLogStoreProvider = Provider<AppLogStore>((ref) => AppLog.store);

final logsProvider = FutureProvider<List<LogEntry>>((ref) async {
  ref.watch(logTickProvider);
  return ref.watch(appLogStoreProvider).read();
});

final logTickProvider = NotifierProvider<LogTick, int>(LogTick.new);

class LogTick extends Notifier<int> {
  @override
  int build() {
    void bump() => state++;
    AppLog.addListener(bump);
    ref.onDispose(() => AppLog.removeListener(bump));
    return 0;
  }

  void bump() => state++;
}

final databaseProvider = Provider<AppDatabase>((ref) => AppDatabase());

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  return SqliteLedgerRepository(ref.watch(databaseProvider));
});

final recurringRuleRepositoryProvider = Provider<RecurringRuleRepository>((
  ref,
) {
  return SqliteRecurringRuleRepository(ref.watch(databaseProvider));
});

final categoryBudgetStoreProvider = Provider<CategoryBudgetStore>((ref) {
  return DeviceCategoryBudgetStore();
});

final autoBackupStoreProvider = Provider<AutoBackupStore>((ref) {
  return DeviceAutoBackupStore();
});

final localBackupArchiveProvider = Provider<LocalBackupArchive>((ref) {
  return DeviceLocalBackupArchive();
});

final incomingCaptureSourceProvider = Provider<IncomingCaptureSource>((ref) {
  return DeviceIncomingCaptureSource();
});

final textRecognizerProvider = Provider<MlKitTextRecognizer>((ref) {
  final recognizer = MlKitTextRecognizer();
  ref.onDispose(recognizer.dispose);
  return recognizer;
});

final fileStoreProvider = Provider((ref) => LocalCaptureFileStore());

final platformCapabilitiesProvider = Provider<PlatformCapabilities>((ref) {
  return const DevicePlatformCapabilities();
});

final modelEndpointPolicyProvider = Provider<ModelEndpointPolicy>((ref) {
  return ModelEndpointPolicy(ref.watch(platformCapabilitiesProvider).platform);
});

final modelSettingsStoreProvider = Provider<ModelSettingsStore>((ref) {
  return PlatformAwareModelSettingsStore(
    DeviceModelSettingsStore(),
    ref.watch(modelEndpointPolicyProvider),
  );
});

final billModelRecognizerProvider = Provider<BillModelRecognizer>((ref) {
  return OpenAiCompatibleBillRecognizer(ref.watch(modelSettingsStoreProvider));
});

final modelChatClientProvider = Provider<ModelChatClient>((ref) {
  return OpenAiCompatibleChatClient(ref.watch(modelSettingsStoreProvider));
});

final chatSkillStoreProvider = Provider<ChatSkillStore>((ref) {
  return DeviceChatSkillStore();
});

final chatHistoryStoreProvider = Provider<ChatHistoryStore>((ref) {
  return DeviceChatHistoryStore(clock: ref.watch(clockProvider));
});

final chatFaqStoreProvider = Provider<ChatFaqStore>((ref) {
  return DeviceChatFaqStore();
});

final assistantProfileStoreProvider = Provider<AssistantProfileStore>((ref) {
  return DeviceAssistantProfileStore();
});

final assistantProfileTickProvider =
    NotifierProvider<AssistantProfileTick, int>(AssistantProfileTick.new);

class AssistantProfileTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final assistantProfileProvider = FutureProvider<AssistantProfile>((ref) async {
  ref.watch(assistantProfileTickProvider);
  return ref.watch(assistantProfileStoreProvider).load();
});

final saveAssistantNameProvider = Provider((ref) {
  return SaveAssistantName(ref.watch(assistantProfileStoreProvider));
});

final resetAssistantNameProvider = Provider((ref) {
  return ResetAssistantName(ref.watch(assistantProfileStoreProvider));
});

final chatFaqTickProvider = NotifierProvider<ChatFaqTick, int>(ChatFaqTick.new);

class ChatFaqTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final chatFaqsProvider = FutureProvider<List<ChatFaq>>((ref) async {
  ref.watch(chatFaqTickProvider);
  return ref.watch(chatFaqStoreProvider).load();
});

final saveChatFaqProvider = Provider((ref) {
  return SaveChatFaq(ref.watch(chatFaqStoreProvider));
});

final deleteChatFaqProvider = Provider((ref) {
  return DeleteChatFaq(ref.watch(chatFaqStoreProvider));
});

final reorderChatFaqsProvider = Provider((ref) {
  return ReorderChatFaqs(ref.watch(chatFaqStoreProvider));
});

final resetChatFaqsProvider = Provider((ref) {
  return ResetChatFaqs(ref.watch(chatFaqStoreProvider));
});

final chatSkillTickProvider = NotifierProvider<ChatSkillTick, int>(
  ChatSkillTick.new,
);

class ChatSkillTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final enabledChatSkillsProvider = FutureProvider<List<ChatSkill>>((ref) async {
  ref.watch(chatSkillTickProvider);
  final disabled = await ref.watch(chatSkillStoreProvider).loadDisabledIds();
  return [
    for (final skill in ChatSkillCatalog.all)
      if (!disabled.contains(skill.id)) skill,
  ];
});

final modelCatalogProvider = Provider<ModelCatalog>((ref) {
  return OpenAiCompatibleModelCatalog();
});

final modelCatalogCacheProvider = Provider<ModelCatalogCache>((ref) {
  return DeviceModelCatalogCache();
});

final releaseCatalogProvider = Provider<ReleaseCatalog>((ref) {
  return GithubReleaseCatalog();
});

final updateInstallerProvider = Provider<UpdateInstaller>((ref) {
  return DeviceUpdateInstaller.create(
    capabilities: ref.watch(platformCapabilitiesProvider),
  );
});

final checkAppUpdateProvider = Provider((ref) {
  return CheckAppUpdate(ref.watch(releaseCatalogProvider));
});

final downloadAppUpdateProvider = Provider((ref) {
  return DownloadAppUpdate(ref.watch(updateInstallerProvider));
});

final installAppUpdateProvider = Provider((ref) {
  return InstallAppUpdate(ref.watch(updateInstallerProvider));
});

final budgetStoreProvider = Provider((ref) => BudgetStore());

final monthlyBudgetProvider = FutureProvider<int>((ref) async {
  ref.watch(ledgerTickProvider);
  return ref.watch(budgetStoreProvider).loadMonthlyFen();
});

final modelSettingsProvider = FutureProvider<ModelSettings>((ref) async {
  ref.watch(ledgerTickProvider);
  return ref.watch(modelSettingsStoreProvider).load();
});

final addManualEntryProvider = Provider((ref) {
  return AddManualEntry(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final queryLedgerProvider = Provider((ref) {
  return QueryLedger(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final ingestCaptureProvider = Provider((ref) {
  return IngestCapture(
    repository: ref.watch(ledgerRepositoryProvider),
    recognizer: ref.watch(textRecognizerProvider),
    fileStore: ref.watch(fileStoreProvider),
    clock: ref.watch(clockProvider),
    settingsStore: ref.watch(modelSettingsStoreProvider),
    modelRecognizer: ref.watch(billModelRecognizerProvider),
  );
});

final ingestCaptureBatchProvider = Provider((ref) {
  return IngestCaptureBatch(ref.watch(ingestCaptureProvider));
});

final chatSkillRegistryProvider = Provider((ref) {
  final repository = ref.watch(ledgerRepositoryProvider);
  final clock = ref.watch(clockProvider);
  final query = LedgerChatQuery(repository, clock);
  final analysis = LedgerChatAnalysis(repository, clock);
  return ChatSkillRegistry([
    LedgerQuerySkill(query),
    LedgerRecordSkill(
      repository: repository,
      addManualEntry: ref.watch(addManualEntryProvider),
      updateTransaction: ref.watch(updateTransactionProvider),
      clock: clock,
      query: query,
    ),
    AssetSkill(repository: repository),
    AccountSkill(
      repository: repository,
      saveAccount: ref.watch(saveAccountProvider),
      reorderAccounts: ref.watch(reorderAccountsProvider),
    ),
    BudgetSkill(
      repository: repository,
      budgetStore: ref.watch(budgetStoreProvider),
      clock: clock,
    ),
    CatalogSkill(
      repository: repository,
      saveCategory: ref.watch(saveCategoryProvider),
      reorderCategories: ref.watch(reorderCategoriesProvider),
    ),
    AnalysisSkill(analysis),
    AnnualBillSkill(analysis),
    InboxSkill(
      repository: repository,
      confirmDraft: ref.watch(confirmDraftProvider),
      updateDraft: ref.watch(updateDraftProvider),
      clock: clock,
    ),
    ImageRecordSkill(),
    FaqSkill(
      store: ref.watch(chatFaqStoreProvider),
      saveFaq: ref.watch(saveChatFaqProvider),
      reorderFaqs: ref.watch(reorderChatFaqsProvider),
    ),
    AssistantSkill(
      store: ref.watch(assistantProfileStoreProvider),
      saveName: ref.watch(saveAssistantNameProvider),
    ),
    RecurringSkill(
      rules: ref.watch(recurringRuleRepositoryProvider),
      ledger: repository,
      saveRule: ref.watch(saveRecurringRuleProvider),
      listDue: ref.watch(listDueRecurringBillsProvider),
      postDue: ref.watch(postDueRecurringBillsProvider),
      clock: clock,
    ),
    CategoryBudgetSkill(
      repository: repository,
      store: ref.watch(categoryBudgetStoreProvider),
      clock: clock,
    ),
    LedgerBatchSkill(
      repository: repository,
      search: ref.watch(searchTransactionsProvider),
      clock: clock,
    ),
    ImportHistorySkill(
      listBatches: ref.watch(listImportBatchSnapshotsProvider),
      getBatch: ref.watch(getImportBatchSnapshotProvider),
    ),
    ExportSkill(exporter: ref.watch(exportLedgerCsvProvider), clock: clock),
    AutoBackupSkill(
      store: ref.watch(autoBackupStoreProvider),
      archive: ref.watch(localBackupArchiveProvider),
      saveSettings: ref.watch(saveAutoBackupSettingsProvider),
      runBackup: ref.watch(runAutoBackupProvider),
    ),
  ]);
});

final chatWithLedgerProvider = Provider((ref) {
  return ChatWithLedger(
    repository: ref.watch(ledgerRepositoryProvider),
    settingsStore: ref.watch(modelSettingsStoreProvider),
    chatClient: ref.watch(modelChatClientProvider),
    registry: ref.watch(chatSkillRegistryProvider),
    skillStore: ref.watch(chatSkillStoreProvider),
    ingestCapture: ref.watch(ingestCaptureProvider),
    ingestCaptureBatch: ref.watch(ingestCaptureBatchProvider),
    profileStore: ref.watch(assistantProfileStoreProvider),
    pendingExecutor: ChatPendingExecutor(
      repository: ref.watch(ledgerRepositoryProvider),
      deleteTransaction: ref.watch(deleteTransactionProvider),
      discardDraft: ref.watch(discardDraftProvider),
      deleteCategory: ref.watch(deleteCategoryProvider),
      deleteAccount: ref.watch(deleteAccountProvider),
      budgetStore: ref.watch(budgetStoreProvider),
      clock: ref.watch(clockProvider),
      deleteFaq: ref.watch(deleteChatFaqProvider),
      resetFaqs: ref.watch(resetChatFaqsProvider),
      resetAssistantName: ref.watch(resetAssistantNameProvider),
      deleteRecurring: ref.watch(deleteRecurringRuleProvider),
      skipRecurring: ref.watch(skipDueRecurringBillProvider),
      saveCategoryBudget: ref.watch(saveCategoryBudgetProvider),
      recategorizeTransactions: ref.watch(recategorizeTransactionsProvider),
      reaccountTransactions: ref.watch(reaccountTransactionsProvider),
      deleteTransactions: ref.watch(deleteTransactionsProvider),
      undoImportBatch: ref.watch(undoImportBatchProvider),
    ),
    clock: ref.watch(clockProvider),
  );
});

final confirmDraftProvider = Provider((ref) {
  return ConfirmDraft(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final updateDraftProvider = Provider((ref) {
  return UpdateDraft(ref.watch(ledgerRepositoryProvider));
});

final discardDraftProvider = Provider((ref) {
  return DiscardDraft(ref.watch(ledgerRepositoryProvider));
});

final updateTransactionProvider = Provider((ref) {
  return UpdateTransaction(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final deleteTransactionProvider = Provider((ref) {
  return DeleteTransaction(ref.watch(ledgerRepositoryProvider));
});

final searchTransactionsProvider = Provider((ref) {
  return SearchTransactions(ref.watch(ledgerRepositoryProvider));
});

final deleteTransactionsProvider = Provider((ref) {
  return DeleteTransactions(ref.watch(ledgerRepositoryProvider));
});

final restoreTransactionsProvider = Provider((ref) {
  return RestoreTransactions(ref.watch(ledgerRepositoryProvider));
});

final recategorizeTransactionsProvider = Provider((ref) {
  return RecategorizeTransactions(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final reaccountTransactionsProvider = Provider((ref) {
  return ReaccountTransactions(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final listImportBatchSnapshotsProvider = Provider((ref) {
  return ListImportBatchSnapshots(ref.watch(ledgerRepositoryProvider));
});

final getImportBatchSnapshotProvider = Provider((ref) {
  return GetImportBatchSnapshot(ref.watch(ledgerRepositoryProvider));
});

final undoImportBatchProvider = Provider((ref) {
  return UndoImportBatch(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final importBatchSnapshotsProvider = FutureProvider((ref) async {
  ref.watch(ledgerTickProvider);
  return ref.watch(listImportBatchSnapshotsProvider).call();
});

final saveAccountProvider = Provider((ref) {
  return SaveAccount(ref.watch(ledgerRepositoryProvider));
});

final deleteAccountProvider = Provider((ref) {
  return DeleteAccount(
    ref.watch(ledgerRepositoryProvider),
    recurringRules: ref.watch(recurringRuleRepositoryProvider),
  );
});

final reorderAccountsProvider = Provider((ref) {
  return ReorderAccounts(ref.watch(ledgerRepositoryProvider));
});

final saveCategoryProvider = Provider((ref) {
  return SaveCategory(ref.watch(ledgerRepositoryProvider));
});

final deleteCategoryProvider = Provider((ref) {
  return DeleteCategory(
    ref.watch(ledgerRepositoryProvider),
    recurringRules: ref.watch(recurringRuleRepositoryProvider),
    categoryBudgets: ref.watch(categoryBudgetStoreProvider),
  );
});

final reorderCategoriesProvider = Provider((ref) {
  return ReorderCategories(ref.watch(ledgerRepositoryProvider));
});

final importFilePickerProvider = Provider<ImportFilePicker>((ref) {
  return DeviceImportFilePicker();
});

final previewLedgerImportProvider = Provider((ref) {
  return PreviewLedgerImport(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final commitLedgerImportProvider = Provider((ref) {
  return CommitLedgerImport(
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final backupFilePickerProvider = Provider<BackupFilePicker>((ref) {
  return DeviceBackupFilePicker();
});

ModelSettingsStore _persistedModelSettingsStore(Ref ref) {
  final store = ref.watch(modelSettingsStoreProvider);
  if (store is PlatformAwareModelSettingsStore) {
    return store.persisted;
  }
  return store;
}

final exportLedgerBackupProvider = Provider((ref) {
  return ExportLedgerBackup(
    repository: ref.watch(ledgerRepositoryProvider),
    budgetStore: ref.watch(budgetStoreProvider),
    settingsStore: _persistedModelSettingsStore(ref),
    clock: ref.watch(clockProvider),
    assistantStore: ref.watch(assistantProfileStoreProvider),
    faqStore: ref.watch(chatFaqStoreProvider),
    skillStore: ref.watch(chatSkillStoreProvider),
    historyStore: ref.watch(chatHistoryStoreProvider),
    catalogCache: ref.watch(modelCatalogCacheProvider),
    recurringRules: ref.watch(recurringRuleRepositoryProvider),
    categoryBudgets: ref.watch(categoryBudgetStoreProvider),
  );
});

final previewLedgerBackupProvider = Provider((ref) {
  return PreviewLedgerBackup();
});

final restoreLedgerBackupProvider = Provider((ref) {
  return RestoreLedgerBackup(
    repository: ref.watch(ledgerRepositoryProvider),
    budgetStore: ref.watch(budgetStoreProvider),
    settingsStore: _persistedModelSettingsStore(ref),
    assistantStore: ref.watch(assistantProfileStoreProvider),
    faqStore: ref.watch(chatFaqStoreProvider),
    skillStore: ref.watch(chatSkillStoreProvider),
    historyStore: ref.watch(chatHistoryStoreProvider),
    catalogCache: ref.watch(modelCatalogCacheProvider),
    recurringRules: ref.watch(recurringRuleRepositoryProvider),
    categoryBudgets: ref.watch(categoryBudgetStoreProvider),
  );
});

final saveRecurringRuleProvider = Provider((ref) {
  return SaveRecurringRule(
    ref.watch(recurringRuleRepositoryProvider),
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final deleteRecurringRuleProvider = Provider((ref) {
  return DeleteRecurringRule(ref.watch(recurringRuleRepositoryProvider));
});

final listDueRecurringBillsProvider = Provider((ref) {
  return ListDueRecurringBills(
    ref.watch(recurringRuleRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final postDueRecurringBillsProvider = Provider((ref) {
  return PostDueRecurringBills(
    ref.watch(recurringRuleRepositoryProvider),
    ref.watch(ledgerRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final skipDueRecurringBillProvider = Provider((ref) {
  return SkipDueRecurringBill(
    ref.watch(recurringRuleRepositoryProvider),
    ref.watch(clockProvider),
  );
});

final saveCategoryBudgetProvider = Provider((ref) {
  return SaveCategoryBudget(
    ref.watch(categoryBudgetStoreProvider),
    ref.watch(ledgerRepositoryProvider),
  );
});

final saveAutoBackupSettingsProvider = Provider((ref) {
  return SaveAutoBackupSettings(ref.watch(autoBackupStoreProvider));
});

final runAutoBackupProvider = Provider((ref) {
  return RunAutoBackup(
    exporter: ref.watch(exportLedgerBackupProvider),
    store: ref.watch(autoBackupStoreProvider),
    archive: ref.watch(localBackupArchiveProvider),
    clock: ref.watch(clockProvider),
  );
});

final markManualBackupProvider = Provider((ref) {
  return MarkManualBackup(
    ref.watch(autoBackupStoreProvider),
    ref.watch(clockProvider),
  );
});

final exportLedgerCsvProvider = Provider((ref) {
  return ExportLedgerCsv(ref.watch(ledgerRepositoryProvider));
});

final recurringRulesProvider = FutureProvider<List<RecurringRule>>((ref) async {
  ref.watch(ledgerTickProvider);
  try {
    return await ref.watch(recurringRuleRepositoryProvider).list();
  } catch (_) {
    return const [];
  }
});

final dueRecurringBillsProvider = FutureProvider<List<RecurringDueItem>>((
  ref,
) async {
  ref.watch(ledgerTickProvider);
  try {
    return await ref.watch(listDueRecurringBillsProvider).call();
  } catch (_) {
    return const [];
  }
});

final categoryBudgetsProvider = FutureProvider<Map<String, int>>((ref) async {
  ref.watch(ledgerTickProvider);
  try {
    return await ref.watch(categoryBudgetStoreProvider).load();
  } catch (_) {
    return const {};
  }
});

final categoryBudgetProgressProvider =
    FutureProvider<List<CategoryBudgetProgress>>((ref) async {
      ref.watch(ledgerTickProvider);
      final now = ref.watch(clockProvider).now();
      final month = DateTime(now.year, now.month);
      try {
        final repo = ref.watch(ledgerRepositoryProvider);
        await repo.ensureSeeded();
        return const CategoryBudgetCalculator().summarize(
          categories: await repo.listCategories(),
          transactions: await repo.listTransactions(),
          budgets: await ref.watch(categoryBudgetStoreProvider).load(),
          month: month,
        );
      } catch (_) {
        return const [];
      }
    });

final autoBackupSettingsProvider = FutureProvider<AutoBackupSettings>((
  ref,
) async {
  ref.watch(ledgerTickProvider);
  try {
    return await ref.watch(autoBackupStoreProvider).load();
  } catch (_) {
    return const AutoBackupSettings();
  }
});

final ledgerTickProvider = NotifierProvider<LedgerTick, int>(LedgerTick.new);

class LedgerTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final accountsProvider = FutureProvider<List<Account>>((ref) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return repo.listAccounts();
});

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return repo.listCategories();
});

final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime>(
  SelectedMonth.new,
);

class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = ref.watch(clockProvider).now();
    return DateTime(now.year, now.month);
  }

  /// 往前没有下限：首页可以翻到任何过去的月份（空月份有自己的空状态），
  /// 分析页只在有账的年份之间跳，由它自己处理。只夹上限：不超过本月。
  void setMonth(DateTime month) {
    state = clampSelectableMonth(month, now: ref.read(clockProvider).now());
  }
}

/// 有账目的年份，加上今年，从新到旧排列。没有数据的年份不出现。
///
/// 年、月、周的选择器都从这里取可选的年份，所以不再有写死的年份下限。
final ledgerYearsProvider = Provider<List<int>>((ref) {
  final transactions = ref.watch(transactionsProvider).value ?? const [];
  final now = ref.watch(clockProvider).now();
  return const PeriodBillCalculator().ledgerYears(transactions, now);
});

/// 最早能选到的月份：第一笔账所在的月份；没有账时是本月。
///
/// 账目还没加载完时是 null：这时不收紧边界（否则首屏会把滑动方向误判成
/// 「到头了」），加载完再按第一笔账收紧。
final earliestMonthProvider = Provider<DateTime?>((ref) {
  final loaded = ref.watch(transactionsProvider);
  if (!loaded.hasValue) return null;
  final now = ref.watch(clockProvider).now();
  return const PeriodBillCalculator().earliestSelectableMonth(
    loaded.requireValue,
    now,
  );
});

class AnalysisLaunch {
  const AnalysisLaunch({
    required this.month,
    required this.type,
    required this.token,
  });

  final DateTime month;
  final TransactionType type;
  final int token;
}

final analysisLaunchProvider =
    NotifierProvider<AnalysisLaunchNotifier, AnalysisLaunch?>(
      AnalysisLaunchNotifier.new,
    );

class AnalysisLaunchNotifier extends Notifier<AnalysisLaunch?> {
  int _token = 0;

  @override
  AnalysisLaunch? build() => null;

  void open({required DateTime month, required TransactionType type}) {
    _token += 1;
    state = AnalysisLaunch(
      month: clampSelectableMonth(month, now: ref.read(clockProvider).now()),
      type: type,
      token: _token,
    );
  }
}

final summaryProvider = FutureProvider<LedgerSummary>((ref) async {
  ref.watch(ledgerTickProvider);
  final month = ref.watch(selectedMonthProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return ref.watch(queryLedgerProvider).summary(month: month);
});

final transactionsProvider = FutureProvider<List<LedgerTransaction>>((
  ref,
) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return repo.listTransactions();
});

final monthlyBillsProvider = FutureProvider<MonthlyBillSummary>((ref) async {
  ref.watch(ledgerTickProvider);
  final year = ref.watch(selectedMonthProvider).year;
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return ref.watch(queryLedgerProvider).monthlyBills(year: year);
});

final annualBillsProvider = FutureProvider<AnnualBillSummary>((ref) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return ref.watch(queryLedgerProvider).annualBills();
});

/// 某个月的月账单详情。
///
/// 数据直接取已经加载好的流水和分类，换月不用再读一遍账本。
final monthlyReportProvider =
    Provider.autoDispose.family<MonthlyReport, DateTime>((ref, month) {
  final transactions = ref.watch(transactionsProvider).value ?? const [];
  final categories = ref.watch(categoriesProvider).value ?? const [];
  return const MonthlyReportCalculator().report(
    transactions: transactions,
    categories: categories,
    month: month,
    now: ref.watch(clockProvider).now(),
  );
});

final draftsProvider = FutureProvider<List<CaptureDraft>>((ref) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return repo.listPendingDrafts();
});
