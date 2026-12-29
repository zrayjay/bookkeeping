import 'package:sqflite/sqflite.dart';

class LedgerDatabaseSchema {
  static const version = 6;

  static Future<void> create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL,
        icon_key TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        sort_order INTEGER NOT NULL,
        icon_key TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        amount_fen INTEGER NOT NULL,
        occurred_at TEXT NOT NULL,
        account_id TEXT NOT NULL,
        counter_account_id TEXT,
        category_id TEXT NOT NULL,
        merchant TEXT NOT NULL,
        note TEXT NOT NULL,
        source TEXT NOT NULL,
        fingerprint TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        import_batch_id TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE import_batches (
        id TEXT PRIMARY KEY,
        source_label TEXT NOT NULL,
        file_name TEXT NOT NULL,
        imported_count INTEGER NOT NULL,
        skipped_count INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        undone_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE drafts (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        amount_fen INTEGER NOT NULL,
        occurred_at TEXT NOT NULL,
        account_id TEXT NOT NULL,
        counter_account_id TEXT,
        category_id TEXT NOT NULL,
        merchant TEXT NOT NULL,
        note TEXT NOT NULL,
        source TEXT NOT NULL,
        fingerprint TEXT NOT NULL,
        raw_text TEXT NOT NULL,
        reason TEXT NOT NULL,
        status TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE merchant_memory (
        merchant TEXT PRIMARY KEY,
        category_id TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_tx_fingerprint ON transactions(fingerprint)');
    await db.execute('CREATE INDEX idx_tx_occurred ON transactions(occurred_at)');
    await db.execute('CREATE INDEX idx_tx_import_batch ON transactions(import_batch_id)');
    await db.execute('CREATE INDEX idx_draft_fingerprint ON drafts(fingerprint)');
    await _createRecurringRules(db);
  }

  static Future<void> _createRecurringRules(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_rules (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        amount_fen INTEGER NOT NULL,
        account_id TEXT NOT NULL,
        counter_account_id TEXT,
        category_id TEXT NOT NULL,
        merchant TEXT NOT NULL,
        note TEXT NOT NULL,
        frequency TEXT NOT NULL,
        interval INTEGER NOT NULL,
        anchor_day INTEGER NOT NULL,
        anchor_month INTEGER,
        weekday INTEGER,
        next_due_at TEXT NOT NULL,
        end_at TEXT,
        enabled INTEGER NOT NULL,
        auto_post INTEGER NOT NULL,
        last_posted_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_recurring_due ON recurring_rules(next_due_at)',
    );
  }

  static Future<void> upgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE drafts ADD COLUMN counter_account_id TEXT');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_draft_fingerprint ON drafts(fingerprint)');
    }
    if (oldVersion < 3) {
      await db.execute("ALTER TABLE categories ADD COLUMN icon_key TEXT NOT NULL DEFAULT ''");
    }
    if (oldVersion < 4) {
      await db.execute('ALTER TABLE transactions ADD COLUMN import_batch_id TEXT');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS import_batches (
          id TEXT PRIMARY KEY,
          source_label TEXT NOT NULL,
          file_name TEXT NOT NULL,
          imported_count INTEGER NOT NULL,
          skipped_count INTEGER NOT NULL,
          created_at TEXT NOT NULL,
          undone_at TEXT
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_tx_import_batch ON transactions(import_batch_id)',
      );
    }
    if (oldVersion < 5) {
      await _createRecurringRules(db);
    }
    if (oldVersion < 6) {
      await db.execute("ALTER TABLE accounts ADD COLUMN icon_key TEXT NOT NULL DEFAULT ''");
    }
  }
}
