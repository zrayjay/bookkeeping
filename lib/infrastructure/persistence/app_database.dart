import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'ledger_database_schema.dart';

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
      version: LedgerDatabaseSchema.version,
      onCreate: LedgerDatabaseSchema.create,
      onUpgrade: LedgerDatabaseSchema.upgrade,
    );
    return _db!;
  }
}
