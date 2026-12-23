import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/ledger_transaction.dart';
import '../../capture/entities/capture_draft.dart';

abstract class LedgerRepository {
  Future<void> ensureSeeded();

  Future<List<Account>> listAccounts();
  Future<void> saveAccount(Account account);
  Future<void> deleteAccount(String id, {required String replacementId});
  Future<int> countAccountUsage(String accountId);
  Future<List<Category>> listCategories();
  Future<void> saveCategory(Category category);
  Future<void> deleteCategory(String id, {required String replacementId});
  Future<int> countCategoryUsage(String categoryId);

  Future<void> saveTransaction(LedgerTransaction transaction);
  Future<void> deleteTransaction(String id);
  Future<LedgerTransaction?> findTransaction(String id);
  Future<List<LedgerTransaction>> listTransactions({DateTime? from, DateTime? to});
  Future<List<LedgerTransaction>> findByFingerprint(String fingerprint);
  Future<List<CaptureDraft>> findDraftsByFingerprint(String fingerprint);
  Future<void> postConfirmedDraft(LedgerTransaction transaction, String draftId);
  Future<void> saveTransactions(List<LedgerTransaction> transactions);
  Future<List<LedgerTransaction>> findRecentSimilar({
    required int amountFen,
    required DateTime around,
    required Duration window,
  });

  Future<void> saveDraft(CaptureDraft draft);
  Future<CaptureDraft?> findDraft(String id);
  Future<List<CaptureDraft>> listPendingDrafts();
  Future<List<CaptureDraft>> listDrafts();
  Future<void> deleteDraft(String id);

  Future<String?> findRememberedCategory(String merchant);
  Future<void> rememberCategory(String merchant, String categoryId);
  Future<Map<String, String>> listMerchantMemory();

  Future<void> replaceLedger({
    required List<Account> accounts,
    required List<Category> categories,
    required List<LedgerTransaction> transactions,
    required List<CaptureDraft> drafts,
    required Map<String, String> merchantMemory,
  });
}
