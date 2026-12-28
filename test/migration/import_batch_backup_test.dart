import 'dart:convert';

import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup roundtrip keeps import batches and batch ids', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 11));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);
    final preview = await PreviewLedgerImport(source, clock).call(fileName: 'a.csv', table: table);
    await CommitLedgerImport(source, clock).call(preview.requireValue);

    final exported = await ExportLedgerBackup(
      repository: source,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
    ).call();
    final decoded = const LedgerBackupCodec().decode(exported.requireValue);
    expect(decoded.requireValue.importBatches, hasLength(1));
    expect(decoded.requireValue.transactions.single.importBatchId, isNotNull);

    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
    ).call(decoded.requireValue);
    expect(restored.isSuccess, isTrue);
    expect(await target.listImportBatches(), hasLength(1));
    expect((await target.listTransactions()).single.importBatchId, isNotNull);
  });

  test('old backup without importBatchId still restores', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 11));
    final exported = await ExportLedgerBackup(
      repository: source,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
    ).call();

    final json = Map<String, Object?>.from(jsonDecode(utf8.decode(exported.requireValue)) as Map);
    json.remove('checksum');
    json.remove('importBatches');
    final transactions = [
      for (final item in json['transactions'] as List)
        Map<String, Object?>.from(item as Map)..remove('importBatchId'),
    ];
    json['transactions'] = transactions;
    final checksum = sha256.convert(utf8.encode(jsonEncode(json))).toString();
    final bytes = utf8.encode(jsonEncode({...json, 'checksum': checksum}));

    final decoded = const LedgerBackupCodec().decode(bytes);
    expect(decoded.isSuccess, isTrue);
    expect(decoded.requireValue.importBatches, isEmpty);
    for (final tx in decoded.requireValue.transactions) {
      expect(tx.importBatchId, isNull);
    }
  });
}
