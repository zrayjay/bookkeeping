import 'package:sqflite/sqflite.dart';

import '../../core/money/money.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import 'app_database.dart';

class SqliteLedgerRepository implements LedgerRepository {
  SqliteLedgerRepository(this._database);

  final AppDatabase _database;

  @override
  Future<void> ensureSeeded() async {
    final db = await _database.database;
    final accounts = await db.query('accounts');
    if (accounts.isNotEmpty) {
      return;
    }
    final batch = db.batch();
    const seedAccounts = [
      ['wechat', '微信', 1],
      ['alipay', '支付宝', 2],
      ['cash', '现金', 3],
      ['bank', '银行卡', 4],
    ];
    for (final row in seedAccounts) {
      batch.insert('accounts', {'id': row[0], 'name': row[1], 'sort_order': row[2]});
    }
    const seedCategories = [
      ['food', '餐饮', 'expense', 1],
      ['transport', '交通', 'expense', 2],
      ['daily', '日用', 'expense', 3],
      ['shopping', '购物', 'expense', 4],
      ['housing', '居住', 'expense', 5],
      ['medical', '医疗', 'expense', 6],
      ['fun', '娱乐', 'expense', 7],
      ['other', '其他', 'expense', 8],
      ['salary', '工资', 'income', 9],
      ['income_other', '其他收入', 'income', 10],
    ];
    for (final row in seedCategories) {
      batch.insert('categories', {
        'id': row[0],
        'name': row[1],
        'type': row[2],
        'sort_order': row[3],
      });
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<List<Account>> listAccounts() async {
    final db = await _database.database;
    final rows = await db.query('accounts', orderBy: 'sort_order ASC');
    return rows
        .map(
          (row) => Account(
            id: row['id']! as String,
            name: row['name']! as String,
            sortOrder: row['sort_order']! as int,
          ),
        )
        .toList();
  }

  @override
  Future<List<Category>> listCategories() async {
    final db = await _database.database;
    final rows = await db.query('categories', orderBy: 'sort_order ASC');
    return rows
        .map(
          (row) => Category(
            id: row['id']! as String,
            name: row['name']! as String,
            type: TransactionType.values.byName(row['type']! as String),
            sortOrder: row['sort_order']! as int,
          ),
        )
        .toList();
  }

  @override
  Future<void> saveTransaction(LedgerTransaction transaction) async {
    final db = await _database.database;
    await db.insert(
      'transactions',
      _txToMap(transaction),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteTransaction(String id) async {
    final db = await _database.database;
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<LedgerTransaction?> findTransaction(String id) async {
    final db = await _database.database;
    final rows = await db.query('transactions', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) {
      return null;
    }
    return _txFromMap(rows.first);
  }

  @override
  Future<List<LedgerTransaction>> listTransactions({DateTime? from, DateTime? to}) async {
    final db = await _database.database;
    final rows = await db.query('transactions', orderBy: 'occurred_at DESC');
    return rows.map(_txFromMap).where((tx) {
      if (from != null && tx.occurredAt.isBefore(from)) return false;
      if (to != null && !tx.occurredAt.isBefore(to)) return false;
      return true;
    }).toList();
  }

  @override
  Future<List<LedgerTransaction>> findByFingerprint(String fingerprint) async {
    final db = await _database.database;
    final rows = await db.query(
      'transactions',
      where: 'fingerprint = ?',
      whereArgs: [fingerprint],
    );
    return rows.map(_txFromMap).toList();
  }

  @override
  Future<List<LedgerTransaction>> findRecentSimilar({
    required int amountFen,
    required DateTime around,
    required Duration window,
  }) async {
    final all = await listTransactions();
    return all.where((tx) {
      final delta = tx.occurredAt.difference(around).abs();
      return tx.amount.fen == amountFen && delta <= window;
    }).toList();
  }

  @override
  Future<void> saveDraft(CaptureDraft draft) async {
    final db = await _database.database;
    await db.insert('drafts', {
      'id': draft.id,
      'type': draft.type.name,
      'amount_fen': draft.amount.fen,
      'occurred_at': draft.occurredAt.toIso8601String(),
      'account_id': draft.accountId,
      'category_id': draft.categoryId,
      'merchant': draft.merchant,
      'note': draft.note,
      'source': draft.source.name,
      'fingerprint': draft.fingerprint,
      'raw_text': draft.rawText,
      'reason': draft.reason,
      'status': draft.status.name,
      'created_at': draft.createdAt.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<CaptureDraft?> findDraft(String id) async {
    final db = await _database.database;
    final rows = await db.query('drafts', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return _draftFromMap(rows.first);
  }

  @override
  Future<List<CaptureDraft>> listPendingDrafts() async {
    final db = await _database.database;
    final rows = await db.query(
      'drafts',
      where: 'status = ?',
      whereArgs: [DraftStatus.pending.name],
      orderBy: 'created_at DESC',
    );
    return rows.map(_draftFromMap).toList();
  }

  @override
  Future<void> deleteDraft(String id) async {
    final db = await _database.database;
    await db.delete('drafts', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<String?> findRememberedCategory(String merchant) async {
    final db = await _database.database;
    final rows = await db.query(
      'merchant_memory',
      where: 'merchant = ?',
      whereArgs: [merchant],
    );
    if (rows.isEmpty) return null;
    return rows.first['category_id'] as String?;
  }

  @override
  Future<void> rememberCategory(String merchant, String categoryId) async {
    final db = await _database.database;
    await db.insert(
      'merchant_memory',
      {'merchant': merchant, 'category_id': categoryId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Map<String, Object?> _txToMap(LedgerTransaction tx) {
    return {
      'id': tx.id,
      'type': tx.type.name,
      'amount_fen': tx.amount.fen,
      'occurred_at': tx.occurredAt.toIso8601String(),
      'account_id': tx.accountId,
      'counter_account_id': tx.counterAccountId,
      'category_id': tx.categoryId,
      'merchant': tx.merchant,
      'note': tx.note,
      'source': tx.source.name,
      'fingerprint': tx.fingerprint,
      'created_at': tx.createdAt.toIso8601String(),
      'updated_at': tx.updatedAt.toIso8601String(),
    };
  }

  LedgerTransaction _txFromMap(Map<String, Object?> row) {
    return LedgerTransaction(
      id: row['id']! as String,
      type: TransactionType.values.byName(row['type']! as String),
      amount: Money.fromFen(row['amount_fen']! as int),
      occurredAt: DateTime.parse(row['occurred_at']! as String),
      accountId: row['account_id']! as String,
      counterAccountId: row['counter_account_id'] as String?,
      categoryId: row['category_id']! as String,
      merchant: row['merchant']! as String,
      note: row['note']! as String,
      source: EntrySource.values.byName(row['source']! as String),
      fingerprint: row['fingerprint']! as String,
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }

  CaptureDraft _draftFromMap(Map<String, Object?> row) {
    return CaptureDraft(
      id: row['id']! as String,
      type: TransactionType.values.byName(row['type']! as String),
      amount: Money.fromFen(row['amount_fen']! as int),
      occurredAt: DateTime.parse(row['occurred_at']! as String),
      accountId: row['account_id']! as String,
      categoryId: row['category_id']! as String,
      merchant: row['merchant']! as String,
      note: row['note']! as String,
      source: EntrySource.values.byName(row['source']! as String),
      fingerprint: row['fingerprint']! as String,
      rawText: row['raw_text']! as String,
      reason: row['reason']! as String,
      status: DraftStatus.values.byName(row['status']! as String),
      createdAt: DateTime.parse(row['created_at']! as String),
    );
  }
}
