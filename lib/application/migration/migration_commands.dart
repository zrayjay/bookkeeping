import 'package:flutter/foundation.dart';

import '../../core/app_version.dart';
import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/ports/model_settings_store.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/migration/ledger_backup.dart';
import '../../infrastructure/migration/ledger_backup_codec.dart';
import '../../infrastructure/settings/budget_store.dart';

class ExportLedgerBackup {
  ExportLedgerBackup({
    required LedgerRepository repository,
    required BudgetStore budgetStore,
    required ModelSettingsStore settingsStore,
    required Clock clock,
    LedgerBackupCodec? codec,
  })  : _repository = repository,
        _budgetStore = budgetStore,
        _settingsStore = settingsStore,
        _clock = clock,
        _codec = codec ?? const LedgerBackupCodec();

  final LedgerRepository _repository;
  final BudgetStore _budgetStore;
  final ModelSettingsStore _settingsStore;
  final Clock _clock;
  final LedgerBackupCodec _codec;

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
  })  : _repository = repository,
        _budgetStore = budgetStore,
        _settingsStore = settingsStore;

  final LedgerRepository _repository;
  final BudgetStore _budgetStore;
  final ModelSettingsStore _settingsStore;

  Future<Result<void>> call(LedgerBackup backup) async {
    final previousAccounts = await _repository.listAccounts();
    final previousCategories = await _repository.listCategories();
    final previousTransactions = await _repository.listTransactions();
    final previousDrafts = await _repository.listDrafts();
    final previousMemory = await _repository.listMerchantMemory();
    final previousBudget = await _budgetStore.loadMonthlyFen();
    final previousSettings = await _settingsStore.load();
    var ledgerReplaced = false;
    try {
      await _repository.replaceLedger(
        accounts: backup.accounts,
        categories: backup.categories,
        transactions: backup.transactions,
        drafts: backup.drafts,
        merchantMemory: backup.merchantMemory,
      );
      ledgerReplaced = true;
      await _budgetStore.saveMonthlyFen(backup.budgetFen);
      await _settingsStore.save(
        ModelSettings(
          enabled: backup.modelSettings.enabled,
          baseUrl: backup.modelSettings.baseUrl,
          apiKey: previousSettings.apiKey,
          model: backup.modelSettings.model,
          vendorId: backup.modelSettings.vendorId,
        ),
      );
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
        );
        await _budgetStore.saveMonthlyFen(previousBudget);
        await _settingsStore.save(previousSettings);
        return const Failure(AppFailure(FailureCode.migrationFailed, '恢复备份失败，当前账本未改动'));
      } catch (rollbackError, rollbackStack) {
        await AppLog.error('migration', '恢复备份回滚失败', error: rollbackError, stackTrace: rollbackStack);
        return const Failure(AppFailure(FailureCode.migrationFailed, '恢复备份失败，请重新导入刚才的备份'));
      }
    }
  }
}
