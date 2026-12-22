import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';

class InMemoryLedgerRepository implements LedgerRepository {
  final List<Account> _accounts = [];
  final List<Category> _categories = [];
  final Map<String, LedgerTransaction> _transactions = {};
  final Map<String, CaptureDraft> _drafts = {};
  final Map<String, String> _memory = {};

  @override
  Future<void> ensureSeeded() async {
    if (_accounts.isNotEmpty) return;
    _accounts.addAll(const [
      Account(id: 'wechat', name: '微信', sortOrder: 1),
      Account(id: 'alipay', name: '支付宝', sortOrder: 2),
      Account(id: 'cash', name: '现金', sortOrder: 3),
      Account(id: 'bank', name: '银行卡', sortOrder: 4),
    ]);
    _categories.addAll(const [
      Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
      Category(id: 'transport', name: '交通', type: TransactionType.expense, sortOrder: 2),
      Category(id: 'other', name: '其他', type: TransactionType.expense, sortOrder: 3),
      Category(id: 'income_other', name: '其他收入', type: TransactionType.income, sortOrder: 4),
    ]);
  }

  @override
  Future<List<Account>> listAccounts() async => List.of(_accounts);

  @override
  Future<List<Category>> listCategories() async => List.of(_categories);

  @override
  Future<void> saveTransaction(LedgerTransaction transaction) async {
    _transactions[transaction.id] = transaction;
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _transactions.remove(id);
  }

  @override
  Future<LedgerTransaction?> findTransaction(String id) async => _transactions[id];

  @override
  Future<List<LedgerTransaction>> listTransactions({DateTime? from, DateTime? to}) async {
    final items = _transactions.values.toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return items;
  }

  @override
  Future<List<LedgerTransaction>> findByFingerprint(String fingerprint) async {
    return _transactions.values.where((tx) => tx.fingerprint == fingerprint).toList();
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
    return _drafts.values.where((draft) => draft.status == DraftStatus.pending).toList();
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
}
