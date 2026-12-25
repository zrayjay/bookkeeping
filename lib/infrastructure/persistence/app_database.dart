import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase();

  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) {
      return existing;
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, 'bookkeeping.db');
    _db = await openDatabase(
      path,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE accounts (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            sort_order INTEGER NOT NULL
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
            updated_at TEXT NOT NULL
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
        await db.execute('CREATE INDEX idx_draft_fingerprint ON drafts(fingerprint)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE drafts ADD COLUMN counter_account_id TEXT');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_draft_fingerprint ON drafts(fingerprint)');
        }
        if (oldVersion < 3) {
          await db.execute("ALTER TABLE categories ADD COLUMN icon_key TEXT NOT NULL DEFAULT ''");
        }
      },
    );
    return _db!;
  }
}
