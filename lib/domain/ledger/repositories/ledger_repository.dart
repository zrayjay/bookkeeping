import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/ledger_transaction.dart';
import '../../capture/entities/capture_draft.dart';

abstract class LedgerRepository {
  Future<void> ensureSeeded();

  Future<List<Account>> listAccounts();
  Future<List<Category>> listCategories();

  Future<void> saveTransaction(LedgerTransaction transaction);
  Future<void> deleteTransaction(String id);
  Future<LedgerTransaction?> findTransaction(String id);
  Future<List<LedgerTransaction>> listTransactions({DateTime? from, DateTime? to});
  Future<List<LedgerTransaction>> findByFingerprint(String fingerprint);
  Future<List<LedgerTransaction>> findRecentSimilar({
    required int amountFen,
    required DateTime around,
    required Duration window,
  });

  Future<void> saveDraft(CaptureDraft draft);
  Future<CaptureDraft?> findDraft(String id);
  Future<List<CaptureDraft>> listPendingDrafts();
  Future<void> deleteDraft(String id);

  Future<String?> findRememberedCategory(String merchant);
  Future<void> rememberCategory(String merchant, String categoryId);
}
