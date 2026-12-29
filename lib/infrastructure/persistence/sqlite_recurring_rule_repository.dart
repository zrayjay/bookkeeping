import 'package:sqflite/sqflite.dart';

import '../../core/time/local_time.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/recurring_rule.dart';
import '../../domain/ledger/repositories/recurring_rule_repository.dart';
import 'app_database.dart';

class SqliteRecurringRuleRepository implements RecurringRuleRepository {
  SqliteRecurringRuleRepository(this._database);

  final AppDatabase _database;

  @override
  Future<List<RecurringRule>> list() async {
    final db = await _database.database;
    final rows = await db.query('recurring_rules', orderBy: 'next_due_at ASC, created_at ASC');
    return rows.map(_fromRow).toList();
  }

  @override
  Future<RecurringRule?> find(String id) async {
    final db = await _database.database;
    final rows = await db.query('recurring_rules', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  @override
  Future<void> save(RecurringRule rule) async {
    final db = await _database.database;
    await db.insert(
      'recurring_rules',
      _toMap(rule),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(String id) async {
    final db = await _database.database;
    await db.delete('recurring_rules', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> replaceAll(List<RecurringRule> rules) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('recurring_rules');
      for (final rule in rules) {
        await txn.insert('recurring_rules', _toMap(rule));
      }
    });
  }

  @override
  Future<void> reassignAccount(String fromId, String toId) async {
    final db = await _database.database;
    await db.update(
      'recurring_rules',
      {'account_id': toId},
      where: 'account_id = ?',
      whereArgs: [fromId],
    );
    await db.update(
      'recurring_rules',
      {'counter_account_id': toId},
      where: 'counter_account_id = ?',
      whereArgs: [fromId],
    );
  }

  @override
  Future<void> reassignCategory(String fromId, String toId) async {
    final db = await _database.database;
    await db.update(
      'recurring_rules',
      {'category_id': toId},
      where: 'category_id = ?',
      whereArgs: [fromId],
    );
  }

  Map<String, Object?> _toMap(RecurringRule rule) {
    return {
      'id': rule.id,
      'type': rule.type.name,
      'amount_fen': rule.amountFen,
      'account_id': rule.accountId,
      'counter_account_id': rule.counterAccountId,
      'category_id': rule.categoryId,
      'merchant': rule.merchant,
      'note': rule.note,
      'frequency': rule.frequency.name,
      'interval': rule.interval,
      'anchor_day': rule.anchorDay,
      'anchor_month': rule.anchorMonth,
      'weekday': rule.weekday,
      'next_due_at': storeLocalTime(rule.nextDueAt),
      'end_at': rule.endAt == null ? null : storeLocalTime(rule.endAt!),
      'enabled': rule.enabled ? 1 : 0,
      'auto_post': rule.autoPost ? 1 : 0,
      'last_posted_at': rule.lastPostedAt == null ? null : storeLocalTime(rule.lastPostedAt!),
      'created_at': storeLocalTime(rule.createdAt),
      'updated_at': storeLocalTime(rule.updatedAt),
    };
  }

  RecurringRule _fromRow(Map<String, Object?> row) {
    return RecurringRule(
      id: row['id']! as String,
      type: TransactionType.values.byName(row['type']! as String),
      amountFen: row['amount_fen']! as int,
      accountId: row['account_id']! as String,
      counterAccountId: row['counter_account_id'] as String?,
      categoryId: row['category_id']! as String,
      merchant: row['merchant']! as String,
      note: row['note']! as String,
      frequency: RecurringFrequency.values.byName(row['frequency']! as String),
      interval: row['interval']! as int,
      anchorDay: row['anchor_day']! as int,
      anchorMonth: row['anchor_month'] as int?,
      weekday: row['weekday'] as int?,
      nextDueAt: parseLocalTime(row['next_due_at']! as String)!,
      endAt: row['end_at'] == null ? null : parseLocalTime(row['end_at']! as String),
      enabled: (row['enabled']! as int) == 1,
      autoPost: (row['auto_post']! as int) == 1,
      lastPostedAt: row['last_posted_at'] == null ? null : parseLocalTime(row['last_posted_at']! as String),
      createdAt: parseLocalTime(row['created_at']! as String)!,
      updatedAt: parseLocalTime(row['updated_at']! as String)!,
    );
  }
}
