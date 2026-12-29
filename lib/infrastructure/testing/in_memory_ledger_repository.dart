import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/import_batch.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';

class InMemoryLedgerRepository implements LedgerRepository {
  final List<Account> _accounts = [];
  final List<Category> _categories = [];
  final Map<String, LedgerTransaction> _transactions = {};
  final Map<String, CaptureDraft> _drafts = {};
  final Map<String, String> _memory = {};
  final Map<String, ImportBatch> _batches = {};

  @override
  Future<void> ensureSeeded() async {
    if (_accounts.isEmpty) {
      _accounts.addAll(const [
        Account(id: 'wechat', name: '微信', sortOrder: 1, iconKey: 'wechat'),
        Account(id: 'alipay', name: '支付宝', sortOrder: 2, iconKey: 'alipay'),
        Account(id: 'cash', name: '现金', sortOrder: 3, iconKey: 'cash'),
        Account(id: 'bank', name: '银行卡', sortOrder: 4, iconKey: 'bank'),
      ]);
    }
    if (_categories.isEmpty) {
      _categories.addAll(const [
        Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1, iconKey: 'restaurant'),
        Category(id: 'transport', name: '交通', type: TransactionType.expense, sortOrder: 2, iconKey: 'bus'),
        Category(id: 'daily', name: '日用', type: TransactionType.expense, sortOrder: 3, iconKey: 'basket'),
        Category(id: 'shopping', name: '购物', type: TransactionType.expense, sortOrder: 4, iconKey: 'bag'),
        Category(id: 'housing', name: '居住', type: TransactionType.expense, sortOrder: 5, iconKey: 'home'),
        Category(id: 'medical', name: '医疗', type: TransactionType.expense, sortOrder: 6, iconKey: 'heart'),
        Category(id: 'fun', name: '娱乐', type: TransactionType.expense, sortOrder: 7, iconKey: 'game'),
        Category(id: 'other', name: '其他', type: TransactionType.expense, sortOrder: 8, iconKey: 'receipt'),
        Category(id: 'salary', name: '工资', type: TransactionType.income, sortOrder: 9, iconKey: 'salary'),
        Category(id: 'income_other', name: '其他收入', type: TransactionType.income, sortOrder: 10, iconKey: 'south_west'),
      ]);
    }
  }

  @override
  Future<List<Account>> listAccounts() async {
    final items = List.of(_accounts)..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return items;
  }

  @override
  Future<void> saveAccount(Account account) async {
    _accounts.removeWhere((item) => item.id == account.id);
    _accounts.add(account);
    _accounts.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  @override
  Future<void> deleteAccount(String id, {required String replacementId}) async {
    _accounts.removeWhere((item) => item.id == id);
    for (final entry in _transactions.entries.toList()) {
      var tx = entry.value;
      if (tx.accountId == id) {
        tx = tx.copyWith(accountId: replacementId);
      }
      if (tx.counterAccountId == id) {
        tx = tx.copyWith(counterAccountId: replacementId);
      }
      if (tx.type == TransactionType.transfer && tx.counterAccountId != null && tx.counterAccountId == tx.accountId) {
        final other = _accounts.where((item) => item.id != tx.accountId).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        if (other.isNotEmpty) {
          tx = tx.copyWith(counterAccountId: other.first.id);
        }
      }
      _transactions[entry.key] = tx;
    }
    for (final entry in _drafts.entries.toList()) {
      var draft = entry.value;
      if (draft.accountId == id) {
        draft = draft.copyWith(accountId: replacementId);
      }
      if (draft.counterAccountId == id) {
        draft = draft.copyWith(counterAccountId: replacementId);
      }
      _drafts[entry.key] = draft;
    }
  }

  @override
  Future<int> countAccountUsage(String accountId) async {
    final tx = _transactions.values
        .where((item) => item.accountId == accountId || item.counterAccountId == accountId)
        .length;
    final drafts = _drafts.values.where((item) => item.accountId == accountId).length;
    return tx + drafts;
  }

  @override
  Future<List<Category>> listCategories() async {
    final items = List.of(_categories)..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return items;
  }

  @override
  Future<void> saveCategory(Category category) async {
    _categories.removeWhere((item) => item.id == category.id);
    _categories.add(category);
  }

  @override
  Future<void> deleteCategory(String id, {required String replacementId}) async {
    _categories.removeWhere((item) => item.id == id);
    for (final entry in _transactions.entries.toList()) {
      if (entry.value.categoryId == id) {
        _transactions[entry.key] = entry.value.copyWith(categoryId: replacementId);
      }
    }
    for (final entry in _drafts.entries.toList()) {
      if (entry.value.categoryId == id) {
        _drafts[entry.key] = entry.value.copyWith(categoryId: replacementId);
      }
    }
    for (final entry in _memory.entries.toList()) {
      if (entry.value == id) {
        _memory[entry.key] = replacementId;
      }
    }
  }

  @override
  Future<int> countCategoryUsage(String categoryId) async {
    final tx = _transactions.values.where((item) => item.categoryId == categoryId).length;
    final drafts = _drafts.values.where((item) => item.categoryId == categoryId).length;
    return tx + drafts;
  }

  @override
  Future<void> saveTransaction(LedgerTransaction transaction) async {
    _transactions[transaction.id] = transaction;
  }

  @override
  Future<void> saveTransactions(List<LedgerTransaction> transactions) async {
    for (final transaction in transactions) {
      await saveTransaction(transaction);
    }
  }

  @override
  Future<void> saveImportBatch(ImportBatch batch) async {
    _batches[batch.id] = batch;
  }

  @override
  Future<ImportBatch?> findImportBatch(String id) async => _batches[id];

  @override
  Future<List<ImportBatch>> listImportBatches() async {
    final items = _batches.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Future<List<LedgerTransaction>> listTransactionsByImportBatch(String batchId) async {
    final items = _transactions.values.where((tx) => tx.importBatchId == batchId).toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return items;
  }

  @override
  Future<void> commitImportedBatch({
    required ImportBatch batch,
    required List<LedgerTransaction> transactions,
    List<Category> createdCategories = const [],
  }) async {
    final previousCategories = List.of(_categories);
    final previousBatches = Map.of(_batches);
    final previousTransactions = Map.of(_transactions);
    try {
      for (final category in createdCategories) {
        await saveCategory(category);
      }
      _batches[batch.id] = batch;
      await saveTransactions(transactions);
    } catch (_) {
      _categories
        ..clear()
        ..addAll(previousCategories);
      _batches
        ..clear()
        ..addAll(previousBatches);
      _transactions
        ..clear()
        ..addAll(previousTransactions);
      rethrow;
    }
  }

  @override
  Future<void> applyImportUndo({
    required ImportBatch batch,
    required List<String> deleteIds,
    required bool markUndone,
  }) async {
    final previousBatches = Map.of(_batches);
    final previousTransactions = Map.of(_transactions);
    try {
      await deleteTransactions(deleteIds);
      if (markUndone) {
        await saveImportBatch(batch);
      }
    } catch (_) {
      _batches
        ..clear()
        ..addAll(previousBatches);
      _transactions
        ..clear()
        ..addAll(previousTransactions);
      rethrow;
    }
  }

  @override
  Future<void> postConfirmedDraft(LedgerTransaction transaction, String draftId) async {
    _transactions[transaction.id] = transaction;
    _drafts.remove(draftId);
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _transactions.remove(id);
  }

  @override
  Future<void> deleteTransactions(List<String> ids) async {
    for (final id in ids) {
      _transactions.remove(id);
    }
  }

  @override
  Future<LedgerTransaction?> findTransaction(String id) async => _transactions[id];

  @override
  Future<List<LedgerTransaction>> listTransactions({DateTime? from, DateTime? to}) async {
    final items = _transactions.values.where((tx) {
      if (from != null && tx.occurredAt.isBefore(from)) return false;
      if (to != null && !tx.occurredAt.isBefore(to)) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return items;
  }

  @override
  Future<List<LedgerTransaction>> findByFingerprint(String fingerprint) async {
    return _transactions.values.where((tx) => tx.fingerprint == fingerprint).toList();
  }

  @override
  Future<List<CaptureDraft>> findDraftsByFingerprint(String fingerprint) async {
    return _drafts.values
        .where((draft) => draft.fingerprint == fingerprint && draft.status == DraftStatus.pending)
        .toList();
  }

  @override
  Future<List<LedgerTransaction>> findRecentSimilar({
    required int amountFen,
    required DateTime around,
    required Duration window,
  }) async {
    return _transactions.values.where((tx) {
      return tx.amount.fen == amountFen && tx.occurredAt.difference(around).abs() <= window;
    }).toList();
  }

  @override
  Future<void> saveDraft(CaptureDraft draft) async {
    _drafts[draft.id] = draft;
  }

  @override
  Future<CaptureDraft?> findDraft(String id) async => _drafts[id];

  @override
  Future<List<CaptureDraft>> listPendingDrafts() async {
    final items = _drafts.values.where((draft) => draft.status == DraftStatus.pending).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Future<List<CaptureDraft>> listDrafts() async {
    final items = _drafts.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Future<void> deleteDraft(String id) async {
    _drafts.remove(id);
  }

  @override
  Future<String?> findRememberedCategory(String merchant) async => _memory[merchant];

  @override
  Future<void> rememberCategory(String merchant, String categoryId) async {
    _memory[merchant] = categoryId;
  }

  @override
  Future<Map<String, String>> listMerchantMemory() async => Map.of(_memory);

  @override
  Future<void> replaceLedger({
    required List<Account> accounts,
    required List<Category> categories,
    required List<LedgerTransaction> transactions,
    required List<CaptureDraft> drafts,
    required Map<String, String> merchantMemory,
    List<ImportBatch> importBatches = const [],
  }) async {
    _accounts
      ..clear()
      ..addAll(accounts)
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    _categories
      ..clear()
      ..addAll(categories);
    _transactions
      ..clear()
      ..addEntries(transactions.map((item) => MapEntry(item.id, item)));
    _drafts
      ..clear()
      ..addEntries(drafts.map((item) => MapEntry(item.id, item)));
    _memory
      ..clear()
      ..addAll(merchantMemory);
    _batches
      ..clear()
      ..addEntries(importBatches.map((item) => MapEntry(item.id, item)));
  }
}
