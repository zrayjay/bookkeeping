import 'package:flutter/foundation.dart';

import '../../core/app_version.dart';
import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/ports/model_catalog_cache.dart';
import '../../domain/capture/ports/model_settings_store.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/ports/assistant_profile_store.dart';
import '../../domain/chat/ports/chat_faq_store.dart';
import '../../domain/chat/ports/chat_history_store.dart';
import '../../domain/chat/ports/chat_skill_store.dart';
import '../../domain/ledger/ports/category_budget_store.dart';
import '../../domain/ledger/entities/recurring_rule.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/repositories/recurring_rule_repository.dart';
import '../../domain/migration/ledger_backup.dart';
import '../../infrastructure/migration/ledger_backup_codec.dart';
import '../../infrastructure/settings/budget_store.dart';

class ExportLedgerBackup {
  ExportLedgerBackup({
    required LedgerRepository repository,
    required BudgetStore budgetStore,
    required ModelSettingsStore settingsStore,
    required Clock clock,
    AssistantProfileStore? assistantStore,
    ChatFaqStore? faqStore,
    ChatSkillStore? skillStore,
    ChatHistoryStore? historyStore,
    ModelCatalogCache? catalogCache,
    RecurringRuleRepository? recurringRules,
    CategoryBudgetStore? categoryBudgets,
    LedgerBackupCodec? codec,
  })  : _repository = repository,
        _budgetStore = budgetStore,
        _settingsStore = settingsStore,
        _clock = clock,
        _assistantStore = assistantStore,
        _faqStore = faqStore,
        _skillStore = skillStore,
        _historyStore = historyStore,
        _catalogCache = catalogCache,
        _recurringRules = recurringRules,
        _categoryBudgets = categoryBudgets,
        _codec = codec ?? const LedgerBackupCodec();

  final LedgerRepository _repository;
  final BudgetStore _budgetStore;
  final ModelSettingsStore _settingsStore;
  final Clock _clock;
  final AssistantProfileStore? _assistantStore;
  final ChatFaqStore? _faqStore;
  final ChatSkillStore? _skillStore;
  final ChatHistoryStore? _historyStore;
  final ModelCatalogCache? _catalogCache;
  final RecurringRuleRepository? _recurringRules;
  final CategoryBudgetStore? _categoryBudgets;
  final LedgerBackupCodec _codec;

  bool get _includesAppData =>
      _assistantStore != null &&
      _faqStore != null &&
      _skillStore != null &&
      _historyStore != null &&
      _catalogCache != null;

  Future<Result<List<int>>> call() async {
    try {
      await _repository.ensureSeeded();
      final settings = await _settingsStore.load();
      final backup = LedgerBackup(
        exportedAt: _clock.now(),
        platform: defaultTargetPlatform.name,
        appVersion: AppVersion.current,
        budgetFen: await _budgetStore.loadMonthlyFen(),
        modelSettings: ModelSettings(
          enabled: settings.enabled,
          baseUrl: settings.baseUrl,
          apiKey: '',
          model: settings.model,
          vendorId: settings.vendorId,
        ),
        accounts: await _repository.listAccounts(),
        categories: await _repository.listCategories(),
        transactions: await _repository.listTransactions(),
        drafts: await _repository.listDrafts(),
        merchantMemory: await _repository.listMerchantMemory(),
        importBatches: await _repository.listImportBatches(),
        recurringRules: _recurringRules == null ? const [] : await _recurringRules.list(),
        categoryBudgets: _categoryBudgets == null ? const {} : await _categoryBudgets.load(),
        includesAppData: _includesAppData,
        assistantName: _includesAppData
            ? (await _assistantStore!.load()).name
            : AssistantProfile.defaultName,
        chatFaqs: _includesAppData ? await _faqStore!.load() : const [],
        disabledSkillIds: _includesAppData ? await _skillStore!.loadDisabledIds() : const {},
        chatHistory: _includesAppData ? await _historyStore!.load() : const [],
        modelCatalog: _includesAppData ? await _catalogCache!.dump() : const {},
      );
      final bytes = _codec.encode(backup);
      await AppLog.info('migration', '已导出备份，账单 ${backup.transactions.length} 笔');
      return Success(bytes);
    } catch (error, stack) {
      await AppLog.error('migration', '导出备份失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.migrationFailed, '导出备份失败'));
    }
  }

  String fileName(DateTime now) {
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    return '记账备份-$stamp.json';
  }
}

class PreviewLedgerBackup {
  PreviewLedgerBackup({LedgerBackupCodec? codec}) : _codec = codec ?? const LedgerBackupCodec();

  final LedgerBackupCodec _codec;

  Result<BackupPreview> call(PickedBackupFile file) {
    final decoded = _codec.decode(file.bytes);
    if (decoded is Failure<LedgerBackup>) {
      return Failure(decoded.failure);
    }
    return Success(BackupPreview(fileName: file.name, backup: decoded.requireValue));
  }
}

class RestoreLedgerBackup {
  RestoreLedgerBackup({
    required LedgerRepository repository,
    required BudgetStore budgetStore,
    required ModelSettingsStore settingsStore,
    AssistantProfileStore? assistantStore,
    ChatFaqStore? faqStore,
    ChatSkillStore? skillStore,
    ChatHistoryStore? historyStore,
    ModelCatalogCache? catalogCache,
    RecurringRuleRepository? recurringRules,
    CategoryBudgetStore? categoryBudgets,
  })  : _repository = repository,
        _budgetStore = budgetStore,
        _settingsStore = settingsStore,
        _assistantStore = assistantStore,
        _faqStore = faqStore,
        _skillStore = skillStore,
        _historyStore = historyStore,
        _catalogCache = catalogCache,
        _recurringRules = recurringRules,
        _categoryBudgets = categoryBudgets;

  final LedgerRepository _repository;
  final BudgetStore _budgetStore;
  final ModelSettingsStore _settingsStore;
  final AssistantProfileStore? _assistantStore;
  final ChatFaqStore? _faqStore;
  final ChatSkillStore? _skillStore;
  final ChatHistoryStore? _historyStore;
  final ModelCatalogCache? _catalogCache;
  final RecurringRuleRepository? _recurringRules;
  final CategoryBudgetStore? _categoryBudgets;

  bool get _canRestoreAppData =>
      _assistantStore != null &&
      _faqStore != null &&
      _skillStore != null &&
      _historyStore != null &&
      _catalogCache != null;

  Future<Result<void>> call(LedgerBackup backup) async {
    final previousAccounts = await _repository.listAccounts();
    final previousCategories = await _repository.listCategories();
    final previousTransactions = await _repository.listTransactions();
    final previousDrafts = await _repository.listDrafts();
    final previousMemory = await _repository.listMerchantMemory();
    final previousBatches = await _repository.listImportBatches();
    final previousBudget = await _budgetStore.loadMonthlyFen();
    final previousSettings = await _settingsStore.load();
    final previousRules = _recurringRules == null ? const <RecurringRule>[] : await _recurringRules.list();
    final previousCategoryBudgets = _categoryBudgets == null ? const <String, int>{} : await _categoryBudgets.load();
    final restoreAppData = backup.includesAppData && _canRestoreAppData;
    final previousAssistant = restoreAppData ? await _assistantStore!.load() : null;
    final previousFaqs = restoreAppData ? await _faqStore!.load() : null;
    final previousSkills = restoreAppData ? await _skillStore!.loadDisabledIds() : null;
    final previousHistory = restoreAppData ? await _historyStore!.load() : null;
    final previousCatalog = restoreAppData ? await _catalogCache!.dump() : null;
    var ledgerReplaced = false;
    try {
      await _repository.replaceLedger(
        accounts: backup.accounts,
        categories: backup.categories,
        transactions: backup.transactions,
        drafts: backup.drafts,
        merchantMemory: backup.merchantMemory,
        importBatches: backup.importBatches,
      );
      ledgerReplaced = true;
      await _budgetStore.saveMonthlyFen(backup.budgetFen);
      await _recurringRules?.replaceAll(backup.recurringRules);
      await _categoryBudgets?.save(backup.categoryBudgets);
      await _settingsStore.save(
        ModelSettings(
          enabled: backup.modelSettings.enabled,
          baseUrl: backup.modelSettings.baseUrl,
          apiKey: previousSettings.apiKey,
          model: backup.modelSettings.model,
          vendorId: backup.modelSettings.vendorId,
        ),
      );
      if (restoreAppData) {
        await _assistantStore!.save(AssistantProfile(name: backup.assistantName));
        await _faqStore!.save(backup.chatFaqs);
        await _skillStore!.saveDisabledIds(backup.disabledSkillIds);
        await _historyStore!.save(backup.chatHistory);
        await _catalogCache!.replaceAll(backup.modelCatalog);
      }
      await AppLog.info(
        'migration',
        '已从 ${backup.platform} 备份恢复，账单 ${backup.transactions.length} 笔',
      );
      return const Success(null);
    } catch (error, stack) {
      await AppLog.error('migration', '恢复备份失败', error: error, stackTrace: stack);
      if (!ledgerReplaced) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '恢复备份失败，当前账本未改动'));
      }
      try {
        await _repository.replaceLedger(
          accounts: previousAccounts,
          categories: previousCategories,
          transactions: previousTransactions,
          drafts: previousDrafts,
          merchantMemory: previousMemory,
          importBatches: previousBatches,
        );
        await _budgetStore.saveMonthlyFen(previousBudget);
        await _settingsStore.save(previousSettings);
        await _recurringRules?.replaceAll(previousRules);
        await _categoryBudgets?.save(previousCategoryBudgets);
        if (restoreAppData) {
          await _assistantStore!.save(previousAssistant!);
          await _faqStore!.save(previousFaqs!);
          await _skillStore!.saveDisabledIds(previousSkills!);
          await _historyStore!.save(previousHistory!);
          await _catalogCache!.replaceAll(previousCatalog!);
        }
        return const Failure(AppFailure(FailureCode.migrationFailed, '恢复备份失败，当前账本未改动'));
      } catch (rollbackError, rollbackStack) {
        await AppLog.error('migration', '恢复备份回滚失败', error: rollbackError, stackTrace: rollbackStack);
        return const Failure(AppFailure(FailureCode.migrationFailed, '恢复备份失败，请重新导入刚才的备份'));
      }
    }
  }
}
