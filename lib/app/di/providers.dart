import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/capture/capture_commands.dart';
import '../../application/ledger/ledger_commands.dart';
import '../../core/time/clock.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_summary.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../infrastructure/files/local_capture_file_store.dart';
import '../../infrastructure/ocr/mlkit_text_recognizer.dart';
import '../../infrastructure/persistence/app_database.dart';
import '../../infrastructure/persistence/sqlite_ledger_repository.dart';

final clockProvider = Provider<Clock>((ref) => const SystemClock());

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
  );
});

final confirmDraftProvider = Provider((ref) {
  return ConfirmDraft(ref.watch(ledgerRepositoryProvider), ref.watch(clockProvider));
});

final discardDraftProvider = Provider((ref) {
  return DiscardDraft(ref.watch(ledgerRepositoryProvider));
});

final deleteTransactionProvider = Provider((ref) {
  return DeleteTransaction(ref.watch(ledgerRepositoryProvider));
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

final summaryProvider = FutureProvider<LedgerSummary>((ref) async {
  ref.watch(ledgerTickProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  await repo.ensureSeeded();
  return ref.watch(queryLedgerProvider).summary();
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
