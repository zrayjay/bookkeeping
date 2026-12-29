import 'package:sqflite/sqflite.dart';

import '../../core/money/money.dart';
import '../../core/time/local_time.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/account_icon_keys.dart';
import '../../domain/ledger/category_icon_keys.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/import_batch.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import 'app_database.dart';

class SqliteLedgerRepository implements LedgerRepository {
  SqliteLedgerRepository(this._database);

  final AppDatabase _database;
  Future<void>? _seeding;

  @override
  Future<void> ensureSeeded() {
    return _seeding ??= _ensureSeeded().whenComplete(() => _seeding = null);
  }

  Future<void> _ensureSeeded() async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final accounts = await txn.query('accounts');
      final categories = await txn.query('categories');
      if (accounts.isNotEmpty && categories.isNotEmpty) {
        return;
      }
      if (accounts.isEmpty) {
        await _insertSeedAccounts(txn);
      }
      if (categories.isEmpty) {
        await _insertSeedCategories(txn);
      }
    });
    await _backfillCategoryIcons(db);
    await _backfillAccountIcons(db);
  }

  Future<void> _backfillAccountIcons(Database db) async {
    final rows = await db.query('accounts', columns: ['id', 'name', 'icon_key']);
    for (final row in rows) {
      final current = '${row['icon_key'] ?? ''}'.trim();
      if (isKnownAccountIcon(current)) continue;
      await db.update(
        'accounts',
        {
          'icon_key': defaultIconKeyForAccount(
            '${row['id'] ?? ''}',
            name: '${row['name'] ?? ''}',
          ),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  Future<void> _backfillCategoryIcons(Database db) async {
    final rows = await db.query('categories', columns: ['id', 'type', 'icon_key']);
    for (final row in rows) {
      final current = '${row['icon_key'] ?? ''}'.trim();
      if (isKnownCategoryIcon(current)) continue;
      final type = '${row['type'] ?? ''}';
      await db.update(
        'categories',
        {
          'icon_key': defaultIconKeyForCategory(
            '${row['id'] ?? ''}',
            income: type == TransactionType.income.name,
          ),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  Future<void> _insertSeedAccounts(Transaction txn) async {
    const seedAccounts = [
      ['wechat', '微信', 1, 'wechat'],
      ['alipay', '支付宝', 2, 'alipay'],
      ['cash', '现金', 3, 'cash'],
      ['bank', '银行卡', 4, 'bank'],
    ];
    for (final row in seedAccounts) {
      await txn.insert(
        'accounts',
        {'id': row[0], 'name': row[1], 'sort_order': row[2], 'icon_key': row[3]},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<void> _insertSeedCategories(Transaction txn) async {
    const seedCategories = [
      ['food', '餐饮', 'expense', 1, 'restaurant'],
      ['transport', '交通', 'expense', 2, 'bus'],
      ['daily', '日用', 'expense', 3, 'basket'],
      ['shopping', '购物', 'expense', 4, 'bag'],
      ['housing', '居住', 'expense', 5, 'home'],
      ['medical', '医疗', 'expense', 6, 'heart'],
      ['fun', '娱乐', 'expense', 7, 'game'],
      ['other', '其他', 'expense', 8, 'receipt'],
      ['salary', '工资', 'income', 9, 'salary'],
      ['income_other', '其他收入', 'income', 10, 'south_west'],
    ];
    for (final row in seedCategories) {
      await txn.insert(
        'categories',
        {
          'id': row[0],
          'name': row[1],
          'type': row[2],
          'sort_order': row[3],
          'icon_key': row[4],
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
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
            iconKey: '${row['icon_key'] ?? ''}',
          ),
        )
        .toList();
  }

  @override
  Future<void> saveAccount(Account account) async {
    final db = await _database.database;
    await db.insert(
      'accounts',
      {
        'id': account.id,
        'name': account.name,
        'sort_order': account.sortOrder,
        'icon_key': account.iconKey,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteAccount(String id, {required String replacementId}) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.update('transactions', {'account_id': replacementId}, where: 'account_id = ?', whereArgs: [id]);
      await txn.update(
        'transactions',
        {'counter_account_id': replacementId},
        where: 'counter_account_id = ?',
        whereArgs: [id],
      );
      await txn.rawUpdate(
        '''
        UPDATE transactions
        SET counter_account_id = COALESCE((
          SELECT id FROM accounts
          WHERE id != transactions.account_id AND id != ?
          ORDER BY sort_order ASC LIMIT 1
        ), counter_account_id)
        WHERE type = 'transfer'
          AND counter_account_id IS NOT NULL
          AND counter_account_id = account_id
        ''',
        [id],
      );
      await txn.update('drafts', {'account_id': replacementId}, where: 'account_id = ?', whereArgs: [id]);
      await txn.update('drafts', {'counter_account_id': replacementId}, where: 'counter_account_id = ?', whereArgs: [id]);
      await txn.delete('accounts', where: 'id = ?', whereArgs: [id]);
    });
  }

  @override
  Future<int> countAccountUsage(String accountId) async {
    final db = await _database.database;
    final tx = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM transactions WHERE account_id = ? OR counter_account_id = ?',
            [accountId, accountId],
          ),
        ) ??
        0;
    final drafts = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM drafts WHERE account_id = ?', [accountId]),
        ) ??
        0;
    return tx + drafts;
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
            iconKey: '${row['icon_key'] ?? ''}',
          ),
        )
        .toList();
  }

  @override
  Future<void> saveCategory(Category category) async {
    final db = await _database.database;
    await db.insert(
      'categories',
      {
        'id': category.id,
        'name': category.name,
        'type': category.type.name,
        'sort_order': category.sortOrder,
        'icon_key': category.iconKey,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteCategory(String id, {required String replacementId}) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.update('transactions', {'category_id': replacementId}, where: 'category_id = ?', whereArgs: [id]);
      await txn.update('drafts', {'category_id': replacementId}, where: 'category_id = ?', whereArgs: [id]);
      await txn.update('merchant_memory', {'category_id': replacementId}, where: 'category_id = ?', whereArgs: [id]);
      await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }

  @override
  Future<int> countCategoryUsage(String categoryId) async {
    final db = await _database.database;
    final tx = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM transactions WHERE category_id = ?', [categoryId]),
        ) ??
        0;
    final drafts = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM drafts WHERE category_id = ?', [categoryId]),
        ) ??
        0;
    return tx + drafts;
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
  Future<void> saveTransactions(List<LedgerTransaction> transactions) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final transaction in transactions) {
        await txn.insert(
          'transactions',
          _txToMap(transaction),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> saveImportBatch(ImportBatch batch) async {
    final db = await _database.database;
    await db.insert(
      'import_batches',
      _batchToMap(batch),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<ImportBatch?> findImportBatch(String id) async {
    final db = await _database.database;
    final rows = await db.query('import_batches', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return _batchFromMap(rows.first);
  }

  @override
  Future<List<ImportBatch>> listImportBatches() async {
    final db = await _database.database;
    final rows = await db.query('import_batches', orderBy: 'created_at DESC');
    return rows.map(_batchFromMap).toList();
  }

  @override
  Future<List<LedgerTransaction>> listTransactionsByImportBatch(String batchId) async {
    final db = await _database.database;
    final rows = await db.query(
      'transactions',
      where: 'import_batch_id = ?',
      whereArgs: [batchId],
      orderBy: 'occurred_at DESC',
    );
    return rows.map(_txFromMap).toList();
  }

  @override
  Future<void> commitImportedBatch({
    required ImportBatch batch,
    required List<LedgerTransaction> transactions,
    List<Category> createdCategories = const [],
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final category in createdCategories) {
        await txn.insert(
          'categories',
          {
            'id': category.id,
            'name': category.name,
            'type': category.type.name,
            'sort_order': category.sortOrder,
            'icon_key': category.iconKey,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.insert(
        'import_batches',
        _batchToMap(batch),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      for (final transaction in transactions) {
        await txn.insert(
          'transactions',
          _txToMap(transaction),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> applyImportUndo({
    required ImportBatch batch,
    required List<String> deleteIds,
    required bool markUndone,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final id in deleteIds) {
        await txn.delete('transactions', where: 'id = ?', whereArgs: [id]);
      }
      if (markUndone) {
        await txn.insert(
          'import_batches',
          _batchToMap(batch),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> postConfirmedDraft(LedgerTransaction transaction, String draftId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert(
        'transactions',
        _txToMap(transaction),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete('drafts', where: 'id = ?', whereArgs: [draftId]);
    });
  }

  @override
  Future<void> deleteTransaction(String id) async {
    final db = await _database.database;
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> deleteTransactions(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.delete('transactions', where: 'id = ?', whereArgs: [id]);
      }
    });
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
  Future<List<CaptureDraft>> findDraftsByFingerprint(String fingerprint) async {
    final db = await _database.database;
    final rows = await db.query(
      'drafts',
      where: 'fingerprint = ? AND status = ?',
      whereArgs: [fingerprint, DraftStatus.pending.name],
    );
    return rows.map(_draftFromMap).toList();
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
      'occurred_at': storeLocalTime(draft.occurredAt),
      'account_id': draft.accountId,
      'counter_account_id': draft.counterAccountId,
      'category_id': draft.categoryId,
      'merchant': draft.merchant,
      'note': draft.note,
      'source': draft.source.name,
      'fingerprint': draft.fingerprint,
      'raw_text': draft.rawText,
      'reason': draft.reason,
      'status': draft.status.name,
      'created_at': storeLocalTime(draft.createdAt),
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
  Future<List<CaptureDraft>> listDrafts() async {
    final db = await _database.database;
    final rows = await db.query('drafts', orderBy: 'created_at DESC');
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

  @override
  Future<Map<String, String>> listMerchantMemory() async {
    final db = await _database.database;
    final rows = await db.query('merchant_memory');
    return {
      for (final row in rows) row['merchant']! as String: row['category_id']! as String,
    };
  }

  @override
  Future<void> replaceLedger({
    required List<Account> accounts,
    required List<Category> categories,
    required List<LedgerTransaction> transactions,
    required List<CaptureDraft> drafts,
    required Map<String, String> merchantMemory,
    List<ImportBatch> importBatches = const [],
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('drafts');
      await txn.delete('merchant_memory');
      await txn.delete('import_batches');
      await txn.delete('categories');
      await txn.delete('accounts');
      for (final account in accounts) {
        await txn.insert('accounts', {
          'id': account.id,
          'name': account.name,
          'sort_order': account.sortOrder,
          'icon_key': account.iconKey,
        });
      }
      for (final category in categories) {
        await txn.insert('categories', {
          'id': category.id,
          'name': category.name,
          'type': category.type.name,
          'sort_order': category.sortOrder,
          'icon_key': category.iconKey,
        });
      }
      for (final batch in importBatches) {
        await txn.insert('import_batches', _batchToMap(batch));
      }
      for (final tx in transactions) {
        await txn.insert('transactions', _txToMap(tx));
      }
      for (final draft in drafts) {
        await txn.insert('drafts', {
          'id': draft.id,
          'type': draft.type.name,
          'amount_fen': draft.amount.fen,
          'occurred_at': storeLocalTime(draft.occurredAt),
          'account_id': draft.accountId,
          'counter_account_id': draft.counterAccountId,
          'category_id': draft.categoryId,
          'merchant': draft.merchant,
          'note': draft.note,
          'source': draft.source.name,
          'fingerprint': draft.fingerprint,
          'raw_text': draft.rawText,
          'reason': draft.reason,
          'status': draft.status.name,
          'created_at': storeLocalTime(draft.createdAt),
        });
      }
      for (final entry in merchantMemory.entries) {
        await txn.insert('merchant_memory', {
          'merchant': entry.key,
          'category_id': entry.value,
        });
      }
    });
  }

  Map<String, Object?> _txToMap(LedgerTransaction tx) {
    return {
      'id': tx.id,
      'type': tx.type.name,
      'amount_fen': tx.amount.fen,
      'occurred_at': storeLocalTime(tx.occurredAt),
      'account_id': tx.accountId,
      'counter_account_id': tx.counterAccountId,
      'category_id': tx.categoryId,
      'merchant': tx.merchant,
      'note': tx.note,
      'source': tx.source.name,
      'fingerprint': tx.fingerprint,
      'created_at': storeLocalTime(tx.createdAt),
      'updated_at': storeLocalTime(tx.updatedAt),
      'import_batch_id': tx.importBatchId,
    };
  }

  LedgerTransaction _txFromMap(Map<String, Object?> row) {
    return LedgerTransaction(
      id: row['id']! as String,
      type: TransactionType.values.byName(row['type']! as String),
      amount: Money.fromFen(row['amount_fen']! as int),
      occurredAt: asLocalTime(DateTime.parse(row['occurred_at']! as String)),
      accountId: row['account_id']! as String,
      counterAccountId: row['counter_account_id'] as String?,
      categoryId: row['category_id']! as String,
      merchant: row['merchant']! as String,
      note: row['note']! as String,
      source: EntrySource.values.byName(row['source']! as String),
      fingerprint: row['fingerprint']! as String,
      createdAt: asLocalTime(DateTime.parse(row['created_at']! as String)),
      updatedAt: asLocalTime(DateTime.parse(row['updated_at']! as String)),
      importBatchId: row['import_batch_id'] as String?,
    );
  }

  Map<String, Object?> _batchToMap(ImportBatch batch) {
    return {
      'id': batch.id,
      'source_label': batch.sourceLabel,
      'file_name': batch.fileName,
      'imported_count': batch.importedCount,
      'skipped_count': batch.skippedCount,
      'created_at': storeLocalTime(batch.createdAt),
      'undone_at': batch.undoneAt == null ? null : storeLocalTime(batch.undoneAt!),
    };
  }

  ImportBatch _batchFromMap(Map<String, Object?> row) {
    final undone = row['undone_at'] as String?;
    return ImportBatch(
      id: row['id']! as String,
      sourceLabel: row['source_label']! as String,
      fileName: row['file_name']! as String,
      importedCount: row['imported_count']! as int,
      skippedCount: row['skipped_count']! as int,
      createdAt: asLocalTime(DateTime.parse(row['created_at']! as String)),
      undoneAt: undone == null || undone.isEmpty ? null : asLocalTime(DateTime.parse(undone)),
    );
  }

  CaptureDraft _draftFromMap(Map<String, Object?> row) {
    return CaptureDraft(
      id: row['id']! as String,
      type: TransactionType.values.byName(row['type']! as String),
      amount: Money.fromFen(row['amount_fen']! as int),
      occurredAt: asLocalTime(DateTime.parse(row['occurred_at']! as String)),
      accountId: row['account_id']! as String,
      counterAccountId: row['counter_account_id'] as String?,
      categoryId: row['category_id']! as String,
      merchant: row['merchant']! as String,
      note: row['note']! as String,
      source: EntrySource.values.byName(row['source']! as String),
      fingerprint: row['fingerprint']! as String,
      rawText: row['raw_text']! as String,
      reason: row['reason']! as String,
      status: DraftStatus.values.byName(row['status']! as String),
      createdAt: asLocalTime(DateTime.parse(row['created_at']! as String)),
    );
  }
}
