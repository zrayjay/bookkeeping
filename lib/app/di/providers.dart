import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/capture/capture_commands.dart';
import '../../application/ledger/account_commands.dart';
import '../../application/ledger/category_commands.dart';
import '../../application/ledger/import_commands.dart';
import '../../application/ledger/ledger_commands.dart';
import '../../application/migration/migration_commands.dart';
import '../../core/logging/app_log.dart';
import '../../core/logging/log_entry.dart';
import '../../core/time/clock.dart';
import '../../domain/logging/app_log_store.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_summary.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/import/import_file_picker.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/migration/ledger_backup.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/ports/bill_model_recognizer.dart';
import '../../domain/capture/ports/model_catalog.dart';
import '../../domain/capture/ports/model_settings_store.dart';
import '../../infrastructure/files/local_capture_file_store.dart';
import '../../infrastructure/import/device_import_file_picker.dart';
import '../../infrastructure/migration/device_backup_file_picker.dart';
import '../../infrastructure/model/openai_compatible_bill_recognizer.dart';
import '../../infrastructure/model/openai_compatible_model_catalog.dart';
import '../../infrastructure/ocr/mlkit_text_recognizer.dart';
import '../../infrastructure/persistence/app_database.dart';
import '../../infrastructure/persistence/sqlite_ledger_repository.dart';
import '../../infrastructure/settings/budget_store.dart';
import '../../infrastructure/settings/device_model_settings_store.dart';

final clockProvider = Provider<Clock>((ref) => const SystemClock());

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

final textRecognizerProvider = Provider<MlKitTextRecognizer>((ref) {
  final recognizer = MlKitTextRecognizer();
  ref.onDispose(recognizer.dispose);
  return recognizer;
});

final fileStoreProvider = Provider((ref) => LocalCaptureFileStore());

final modelSettingsStoreProvider = Provider<ModelSettingsStore>((ref) {
  return DeviceModelSettingsStore();
});

final billModelRecognizerProvider = Provider<BillModelRecognizer>((ref) {
  return OpenAiCompatibleBillRecognizer(ref.watch(modelSettingsStoreProvider));
});

final modelCatalogProvider = Provider<ModelCatalog>((ref) {
  return OpenAiCompatibleModelCatalog();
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
  return AddManualEntry(ref.watch(ledgerRepositoryProvider), ref.watch(clockProvider));
});

final queryLedgerProvider = Provider((ref) {
  return QueryLedger(ref.watch(ledgerRepositoryProvider), ref.watch(clockProvider));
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

final confirmDraftProvider = Provider((ref) {
  return ConfirmDraft(ref.watch(ledgerRepositoryProvider), ref.watch(clockProvider));
});

final updateDraftProvider = Provider((ref) {
  return UpdateDraft(ref.watch(ledgerRepositoryProvider));
});

final discardDraftProvider = Provider((ref) {
  return DiscardDraft(ref.watch(ledgerRepositoryProvider));
});

final updateTransactionProvider = Provider((ref) {
  return UpdateTransaction(ref.watch(ledgerRepositoryProvider), ref.watch(clockProvider));
});

final deleteTransactionProvider = Provider((ref) {
  return DeleteTransaction(ref.watch(ledgerRepositoryProvider));
});

final saveAccountProvider = Provider((ref) {
  return SaveAccount(ref.watch(ledgerRepositoryProvider));
});

final deleteAccountProvider = Provider((ref) {
  return DeleteAccount(ref.watch(ledgerRepositoryProvider));
});

final reorderAccountsProvider = Provider((ref) {
  return ReorderAccounts(ref.watch(ledgerRepositoryProvider));
});

final saveCategoryProvider = Provider((ref) {
  return SaveCategory(ref.watch(ledgerRepositoryProvider));
});

final deleteCategoryProvider = Provider((ref) {
  return DeleteCategory(ref.watch(ledgerRepositoryProvider));
});

final reorderCategoriesProvider = Provider((ref) {
  return ReorderCategories(ref.watch(ledgerRepositoryProvider));
});

final importFilePickerProvider = Provider<ImportFilePicker>((ref) {
  return DeviceImportFilePicker();
});

final previewLedgerImportProvider = Provider((ref) {
  return PreviewLedgerImport(ref.watch(ledgerRepositoryProvider), ref.watch(clockProvider));
});

final commitLedgerImportProvider = Provider((ref) {
  return CommitLedgerImport(ref.watch(ledgerRepositoryProvider), ref.watch(clockProvider));
});

final backupFilePickerProvider = Provider<BackupFilePicker>((ref) {
  return DeviceBackupFilePicker();
});

final exportLedgerBackupProvider = Provider((ref) {
  return ExportLedgerBackup(
    repository: ref.watch(ledgerRepositoryProvider),
    budgetStore: ref.watch(budgetStoreProvider),
    settingsStore: ref.watch(modelSettingsStoreProvider),
    clock: ref.watch(clockProvider),
  );
});

final previewLedgerBackupProvider = Provider((ref) {
  return PreviewLedgerBackup();
});

final restoreLedgerBackupProvider = Provider((ref) {
  return RestoreLedgerBackup(
    repository: ref.watch(ledgerRepositoryProvider),
    budgetStore: ref.watch(budgetStoreProvider),
    settingsStore: ref.watch(modelSettingsStoreProvider),
  );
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

final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime>(SelectedMonth.new);

class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void setMonth(DateTime month) {
    final now = DateTime.now();
    final current = DateTime(now.year, now.month);
    final next = DateTime(month.year, month.month);
    state = next.isAfter(current) ? current : next;
  }
}

final summaryProvider = FutureProvider<LedgerSummary>((ref) async {
  ref.watch(ledgerTickProvider);
  final month = ref.watch(selectedMonthProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return ref.watch(queryLedgerProvider).summary(month: month);
});

final transactionsProvider = FutureProvider<List<LedgerTransaction>>((ref) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return repo.listTransactions();
});

final draftsProvider = FutureProvider<List<CaptureDraft>>((ref) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return repo.listPendingDrafts();
});
