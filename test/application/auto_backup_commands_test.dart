import 'package:bookkeeping/application/migration/auto_backup_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_auto_backup_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_local_backup_archive.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('auto backup writes a local file and rotates old copies', () async {
    final ledger = InMemoryLedgerRepository();
    await ledger.ensureSeeded();
    final store = InMemoryAutoBackupStore();
    await store.save(
      (await store.load()).copyWith(enabled: true, intervalDays: 7, keepCount: 2),
    );
    final archive = InMemoryLocalBackupArchive();
    final clock = FixedClock(DateTime(2026, 12, 28, 9));
    final exporter = ExportLedgerBackup(
      repository: ledger,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
    );
    final runner = RunAutoBackup(
      exporter: exporter,
      store: store,
      archive: archive,
      clock: clock,
    );

    expect((await runner.call()).isSuccess, isTrue);
    expect((await store.load()).lastBackupAt, DateTime(2026, 12, 28, 9));
    expect(await archive.list(), hasLength(1));

    expect((await runner.call()).isFailure, isTrue);

    await archive.write(fileName: 'old-1.json', bytes: [1], createdAt: DateTime(2026, 12, 1));
    await archive.write(fileName: 'old-2.json', bytes: [2], createdAt: DateTime(2026, 12, 2));
    await archive.prune(keepCount: 2);
    expect(await archive.list(), hasLength(2));
  });
}
