import 'dart:convert';

import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/capture_draft.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/ports/model_settings_store.dart';
import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/migration/ledger_backup.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/settings/budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const codec = LedgerBackupCodec();
  final clock = FixedClock(DateTime(2026, 12, 24, 12, 40));

  Future<List<int>> exportRepo(
    InMemoryLedgerRepository repo, {
    InMemoryBudgetStore? budget,
    InMemoryModelSettingsStore? settings,
  }) async {
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: budget ?? InMemoryBudgetStore(),
      settingsStore: settings ?? InMemoryModelSettingsStore(),
      clock: clock,
    ).call();
    return exported.requireValue;
  }

  Map<String, Object?> decodeMap(List<int> bytes) {
    return Map<String, Object?>.from(jsonDecode(utf8.decode(bytes)) as Map);
  }

  List<int> encodeMap(Map<String, Object?> json) => utf8.encode(jsonEncode(json));

  List<int> resign(Map<String, Object?> json) {
    final payload = Map<String, Object?>.from(json)..remove('checksum');
    final checksum = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    return encodeMap({...payload, 'checksum': checksum});
  }

  Future<Map<String, Object?>> seededExport({bool withTx = true}) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    if (withTx) {
      await AddManualEntry(repo, clock).call(
        AddManualEntryCommand(
          type: TransactionType.expense,
          amountYuan: '8.00',
          accountId: 'wechat',
          categoryId: 'food',
          merchant: '面馆',
          note: '',
          occurredAt: DateTime(2026, 12, 21, 12),
        ),
      );
    }
    return decodeMap(await exportRepo(repo));
  }

  test('roundtrip keeps transfer, refund, draft, custom names and merchant memory', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    await source.saveAccount(const Account(id: 'credit', name: '信用卡', sortOrder: 5));
    await source.saveCategory(
      const Category(id: 'custom_food', name: '外卖', type: TransactionType.expense, sortOrder: 11),
    );
    await AddManualEntry(source, clock).call(
      AddManualEntryCommand(
        type: TransactionType.transfer,
        amountYuan: '200.00',
        accountId: 'wechat',
        counterAccountId: 'cash',
        categoryId: 'other',
        merchant: '',
        note: '取现',
        occurredAt: DateTime(2026, 12, 21, 9, 8, 7),
      ),
    );
    await AddManualEntry(source, clock).call(
      AddManualEntryCommand(
        type: TransactionType.refund,
        amountYuan: '3.00',
        accountId: 'alipay',
        categoryId: 'food',
        merchant: '面馆',
        note: '退款',
        occurredAt: DateTime(2026, 12, 22, 18),
      ),
    );
    await source.saveDraft(
      CaptureDraft(
        id: 'draft-1',
        type: TransactionType.expense,
        amount: const Money.fromFen(1250),
        occurredAt: DateTime(2026, 12, 23, 8, 30),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '便利店',
        note: '',
        source: EntrySource.screenshot,
        fingerprint: 'shot-1',
        rawText: '支付成功 12.50',
        reason: '金额待确认',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 23, 8, 31),
      ),
    );
    await source.rememberCategory('便利店', 'food');

    final decoded = codec.decode(await exportRepo(source));
    expect(decoded.isSuccess, isTrue, reason: decoded.isFailure ? decoded.failure.message : '');
    expect(decoded.requireValue.transactions, hasLength(2));
    expect(decoded.requireValue.drafts, hasLength(1));
    expect(decoded.requireValue.accounts.any((item) => item.name == '信用卡'), isTrue);
    expect(decoded.requireValue.categories.any((item) => item.name == '外卖'), isTrue);
    expect(decoded.requireValue.merchantMemory['便利店'], 'food');
    expect(decoded.requireValue.transactions.any((item) => item.type == TransactionType.transfer), isTrue);
    expect(decoded.requireValue.transactions.any((item) => item.type == TransactionType.refund), isTrue);
    expect(decoded.requireValue.drafts.single.source, EntrySource.screenshot);
  });

  test('empty ledger backup roundtrips accounts and categories', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final decoded = codec.decode(await exportRepo(repo));
    expect(decoded.isSuccess, isTrue, reason: decoded.isFailure ? decoded.failure.message : '');
    expect(decoded.requireValue.transactions, isEmpty);
    expect(decoded.requireValue.accounts, hasLength(4));
    expect(decoded.requireValue.categories, isNotEmpty);
  });

  test('utc timestamps survive checksum roundtrip', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'tx-utc',
        type: TransactionType.expense,
        amount: const Money.fromFen(100),
        occurredAt: DateTime.utc(2026, 12, 21, 4, 0, 0),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        source: EntrySource.manual,
        fingerprint: 'utc-1',
        createdAt: DateTime.utc(2026, 12, 21, 4, 0, 1),
        updatedAt: DateTime.utc(2026, 12, 21, 4, 0, 2),
      ),
    );
    final decoded = codec.decode(await exportRepo(repo));
    expect(decoded.isSuccess, isTrue, reason: decoded.isFailure ? decoded.failure.message : '');
    expect(decoded.requireValue.transactions.single.occurredAt.isUtc, isFalse);
  });

  test('export strips api key and records current app version', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final settings = InMemoryModelSettingsStore(
      const ModelSettings(
        enabled: true,
        baseUrl: 'https://example.com',
        apiKey: 'sk-secret',
        model: 'demo',
        vendorId: 'custom',
      ),
    );
    final bytes = await exportRepo(repo, settings: settings);
    final text = utf8.decode(bytes);
    expect(text, isNot(contains('sk-secret')));
    expect(text, isNot(contains('apiKey')));
    final decoded = codec.decode(bytes).requireValue;
    expect(decoded.modelSettings.apiKey, isEmpty);
    expect(decoded.modelSettings.model, 'demo');
    expect(decoded.appVersion, '0.0.1');
  });

  test('export file name uses local timestamp', () {
    final name = ExportLedgerBackup(
      repository: InMemoryLedgerRepository(),
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
    ).fileName(DateTime(2026, 12, 24, 9, 5));
    expect(name, '记账备份-20261224-0905.json');
  });

  test('rejects empty, oversized, non-json and foreign files', () {
    expect(codec.decode(const []).failure.message, '备份文件是空的');
    expect(codec.decode(List<int>.filled(BackupLimits.maxFileBytes + 1, 1)).failure.message, '备份文件超过 20 MB');
    expect(codec.decode(utf8.encode('not-json')).failure.message, '无法读取备份文件');
    expect(codec.decode(utf8.encode('[]')).failure.message, '这不是有效的记账备份');
    expect(codec.decode(utf8.encode('{"format":"other","version":1}')).failure.message, '这不是记账 App 的备份文件');
  });

  test('rejects invalid and future backup versions', () async {
    final json = await seededExport(withTx: false);

    json['version'] = 0;
    expect(codec.decode(encodeMap(json)).failure.message, '备份版本无效');

    json['version'] = '1';
    expect(codec.decode(encodeMap(json)).failure.message, '备份版本无效');

    json['version'] = 99;
    expect(codec.decode(encodeMap(json)).failure.message, '备份版本过高，请先升级 App');
  });

  test('rejects tampered payload even when json stays valid', () async {
    final json = await seededExport(withTx: false);
    json['budgetFen'] = 12345;
    expect(codec.decode(encodeMap(json)).failure.message, '备份文件已损坏，请重新导出');
  });

  test('rejects missing checksum and missing ledger skeleton', () async {
    final json = await seededExport(withTx: false);
    json.remove('checksum');
    expect(codec.decode(encodeMap(json)).isFailure, isTrue);

    final emptyAccounts = await seededExport(withTx: false);
    emptyAccounts['accounts'] = [];
    expect(codec.decode(resign(emptyAccounts)).failure.message, contains('支付方式或分类'));
  });

  test('rejects dangling references, duplicate ids and invalid transfers', () async {
    final original = await seededExport();

    Map<String, Object?> clone() => decodeMap(encodeMap(original));

    final dangling = clone();
    ((dangling['transactions'] as List).first as Map)['accountId'] = 'missing';
    expect(codec.decode(resign(dangling)).failure.message, contains('支付方式或分类'));

    final duplicateAccount = clone();
    (duplicateAccount['accounts'] as List).add({'id': 'wechat', 'name': '微信2', 'sortOrder': 9});
    expect(codec.decode(resign(duplicateAccount)).failure.message, contains('重复'));

    final badTransfer = clone();
    final tx = Map<String, Object?>.from((badTransfer['transactions'] as List).first as Map);
    tx['type'] = 'transfer';
    tx['counterAccountId'] = 'wechat';
    (badTransfer['transactions'] as List)[0] = tx;
    expect(codec.decode(resign(badTransfer)).failure.message, contains('转账'));

    final zeroAmount = clone();
    ((zeroAmount['transactions'] as List).first as Map)['amountFen'] = 0;
    expect(codec.decode(resign(zeroAmount)).failure.message, contains('无效账单'));
  });

  test('rejects duplicate transaction ids, invalid dates, unknown enums and dangling drafts', () async {
    final original = await seededExport();
    Map<String, Object?> clone() => decodeMap(encodeMap(original));

    final duplicateTx = clone();
    final first = Map<String, Object?>.from((duplicateTx['transactions'] as List).first as Map);
    (duplicateTx['transactions'] as List).add(Map<String, Object?>.from(first));
    expect(codec.decode(resign(duplicateTx)).failure.message, contains('重复'));

    final badDate = clone();
    ((badDate['transactions'] as List).first as Map)['occurredAt'] = 'not-a-date';
    expect(codec.decode(resign(badDate)).failure.message, contains('时间'));

    final badType = clone();
    ((badType['transactions'] as List).first as Map)['type'] = 'bonus';
    expect(codec.decode(resign(badType)).failure.message, contains('类型'));

    final danglingDraft = clone();
    danglingDraft['drafts'] = [
      {
        'id': 'draft-x',
        'type': 'expense',
        'amountFen': 100,
        'occurredAt': '2026-12-21T12:00:00.000',
        'accountId': 'missing',
        'categoryId': 'food',
        'merchant': '店',
        'note': '',
        'source': 'screenshot',
        'fingerprint': 'x',
        'rawText': '',
        'reason': '',
        'status': 'pending',
        'createdAt': '2026-12-21T12:00:00.000',
      },
    ];
    expect(codec.decode(resign(danglingDraft)).failure.message, contains('待确认'));
  });

  test('rejects invalid transfer drafts and dangling merchant memory', () async {
    final original = await seededExport(withTx: false);
    original['drafts'] = [
      {
        'id': 'draft-transfer',
        'type': 'transfer',
        'amountFen': 100,
        'occurredAt': '2026-12-21T12:00:00.000',
        'accountId': 'wechat',
        'counterAccountId': 'wechat',
        'categoryId': 'other',
        'merchant': '',
        'note': '',
        'source': 'manual',
        'fingerprint': 't',
        'rawText': '',
        'reason': '',
        'status': 'pending',
        'createdAt': '2026-12-21T12:00:00.000',
      },
    ];
    expect(codec.decode(resign(original)).failure.message, contains('转账'));

    final memory = await seededExport(withTx: false);
    memory['merchantMemory'] = {'面馆': 'missing-category'};
    expect(codec.decode(resign(memory)).failure.message, contains('分类'));
  });

  test('rejects negative budget, empty names and fractional amounts', () async {
    final negativeBudget = await seededExport(withTx: false);
    negativeBudget['budgetFen'] = -1;
    expect(codec.decode(resign(negativeBudget)).failure.message, contains('预算'));

    final emptyName = await seededExport(withTx: false);
    ((emptyName['accounts'] as List).first as Map)['name'] = '  ';
    expect(codec.decode(resign(emptyName)).failure.message, contains('空的支付方式或分类'));

    final fractional = await seededExport();
    ((fractional['transactions'] as List).first as Map)['amountFen'] = 12.5;
    expect(codec.decode(resign(fractional)).failure.message, contains('无效账单'));
  });

  test('accepts utf8 bom backups', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final bytes = await exportRepo(repo);
    final decoded = codec.decode([0xEF, 0xBB, 0xBF, ...bytes]);
    expect(decoded.isSuccess, isTrue, reason: decoded.isFailure ? decoded.failure.message : '');
  });

  test('restore replaces current ledger and keeps the local api key', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    await AddManualEntry(source, clock).call(
      AddManualEntryCommand(
        type: TransactionType.income,
        amountYuan: '100.00',
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '公司',
        note: '',
        occurredAt: DateTime(2026, 12, 20, 10),
      ),
    );
    final backup = codec.decode(await exportRepo(source)).requireValue;

    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    await AddManualEntry(target, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '9.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '旧账',
        note: '',
        occurredAt: DateTime(2026, 12, 19, 10),
      ),
    );
    final settings = InMemoryModelSettingsStore(
      const ModelSettings(enabled: false, baseUrl: '', apiKey: 'local-key', model: ''),
    );
    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: settings,
    ).call(backup);

    expect(restored.isSuccess, isTrue);
    final txs = await target.listTransactions();
    expect(txs, hasLength(1));
    expect(txs.single.merchant, '公司');
    expect((await settings.load()).apiKey, 'local-key');
  });

  test('restore can replace custom payment methods and drafts', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    await source.saveAccount(const Account(id: 'credit', name: '信用卡', sortOrder: 5));
    await source.saveDraft(
      CaptureDraft(
        id: 'draft-keep',
        type: TransactionType.income,
        amount: const Money.fromFen(5000),
        occurredAt: DateTime(2026, 12, 18, 9),
        accountId: 'credit',
        categoryId: 'salary',
        merchant: '公司',
        note: '',
        source: EntrySource.camera,
        fingerprint: 'cam-1',
        rawText: '入账',
        reason: '待确认',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 18, 9, 1),
      ),
    );
    final backup = codec.decode(await exportRepo(source)).requireValue;

    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
    ).call(backup);
    expect(restored.isSuccess, isTrue);
    expect((await target.listAccounts()).any((item) => item.id == 'credit'), isTrue);
    expect((await target.listDrafts()).single.id, 'draft-keep');
  });

  test('old backups without account icons restore with defaults', () async {
    final json = await seededExport(withTx: false);
    for (final item in json['accounts'] as List) {
      (item as Map).remove('iconKey');
    }
    (json['accounts'] as List).add({
      'id': 'credit',
      'name': '信用卡',
      'sortOrder': 5,
    });
    final decoded = codec.decode(resign(json));
    expect(decoded.isSuccess, isTrue);
    final accounts = decoded.requireValue.accounts;
    expect(accounts.firstWhere((item) => item.id == 'wechat').iconKey, 'wechat');
    expect(accounts.firstWhere((item) => item.id == 'credit').iconKey, 'credit');
  });

  test('failed restore rolls back ledger budget and settings', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    final backup = codec.decode(await exportRepo(source)).requireValue;

    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    await AddManualEntry(target, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '9.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '旧账',
        note: '',
        occurredAt: DateTime(2026, 12, 19, 10),
      ),
    );
    final budget = InMemoryBudgetStore();
    await budget.saveMonthlyFen(5000);
    final settings = _FailingSettingsStore(
      const ModelSettings(enabled: true, baseUrl: 'https://example.com', apiKey: 'keep', model: 'demo'),
    );

    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: budget,
      settingsStore: settings,
    ).call(backup);

    expect(restored.isFailure, isTrue);
    expect((await target.listTransactions()).single.merchant, '旧账');
    expect(await budget.loadMonthlyFen(), 5000);
    expect((await settings.load()).apiKey, 'keep');
  });

  test('failed budget save also rolls back replaced ledger', () async {
    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    final backup = codec.decode(await exportRepo(source)).requireValue;

    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    await AddManualEntry(target, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '9.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '旧账',
        note: '',
        occurredAt: DateTime(2026, 12, 19, 10),
      ),
    );
    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: _FailingBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
    ).call(backup);
    expect(restored.isFailure, isTrue);
    expect((await target.listTransactions()).single.merchant, '旧账');
  });

  test('preview reports decode errors without throwing', () {
    final preview = PreviewLedgerBackup().call(
      PickedBackupFile(name: 'bad.json', bytes: utf8.encode('{')),
    );
    expect(preview.isFailure, isTrue);
    expect(preview.failure.message, '无法读取备份文件');
  });
}

class _FailingSettingsStore implements ModelSettingsStore {
  _FailingSettingsStore(this._settings);

  ModelSettings _settings;
  var _saves = 0;

  @override
  Future<ModelSettings> load() async => _settings;

  @override
  Future<void> save(ModelSettings settings) async {
    _saves += 1;
    if (_saves == 1) {
      throw StateError('save failed');
    }
    _settings = settings;
  }
}

class _FailingBudgetStore extends BudgetStore {
  @override
  Future<int> loadMonthlyFen() async => 0;

  @override
  Future<void> saveMonthlyFen(int fen) async {
    throw StateError('budget save failed');
  }
}
