import 'package:bookkeeping/application/ledger/account_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/migration/ledger_backup.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup roundtrip keeps ledger data and ignores platform', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 11));
    await AddManualEntry(source, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '18.50',
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '午饭',
        occurredAt: DateTime(2026, 12, 22, 12),
      ),
    );
    await SaveAccount(source).call(name: '信用卡');
    await source.rememberCategory('面馆', 'food');
    final budget = InMemoryBudgetStore();
    await budget.saveMonthlyFen(180000);
    final settings = InMemoryModelSettingsStore(
      const ModelSettings(
        enabled: true,
        baseUrl: 'https://example.com',
        apiKey: 'sk-secret',
        model: 'demo',
        vendorId: 'custom',
      ),
    );

    final exported = await ExportLedgerBackup(
      repository: source,
      budgetStore: budget,
      settingsStore: settings,
      clock: clock,
    ).call();
    expect(exported.isSuccess, isTrue);
    expect(String.fromCharCodes(exported.requireValue), isNot(contains('sk-secret')));

    final decoded = const LedgerBackupCodec().decode(exported.requireValue);
    expect(decoded.isSuccess, isTrue);
    expect(decoded.requireValue.transactions, hasLength(1));
    expect(decoded.requireValue.budgetFen, 180000);
    expect(decoded.requireValue.modelSettings.apiKey, isEmpty);

    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    final targetBudget = InMemoryBudgetStore();
    final targetSettings = InMemoryModelSettingsStore(
      const ModelSettings(
        enabled: false,
        baseUrl: '',
        apiKey: 'keep-me',
        model: '',
      ),
    );
    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: targetBudget,
      settingsStore: targetSettings,
    ).call(decoded.requireValue);

    expect(restored.isSuccess, isTrue);
    final txs = await target.listTransactions();
    expect(txs, hasLength(1));
    expect(txs.first.merchant, '面馆');
    expect(await target.findRememberedCategory('面馆'), 'food');
    expect((await target.listAccounts()).any((item) => item.name == '信用卡'), isTrue);
    expect(
      (await target.listAccounts()).firstWhere((item) => item.name == '信用卡').iconKey,
      'credit',
    );
    expect(await targetBudget.loadMonthlyFen(), 180000);
    final nextSettings = await targetSettings.load();
    expect(nextSettings.model, 'demo');
    expect(nextSettings.apiKey, 'keep-me');
  });

  test('rejects tampered backup files', () {
    const codec = LedgerBackupCodec();
    final result = codec.decode('{"format":"bookkeeping.backup","version":1}'.codeUnits);
    expect(result.isFailure, isTrue);
  });

  test('preview accepts a picked backup file', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: FixedClock(DateTime(2026, 12, 23, 11)),
    ).call();
    final preview = PreviewLedgerBackup().call(
      PickedBackupFile(name: '记账备份.json', bytes: exported.requireValue),
    );
    expect(preview.isSuccess, isTrue);
    expect(preview.requireValue.fileName, '记账备份.json');
  });
}
