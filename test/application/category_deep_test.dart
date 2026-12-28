import 'dart:convert';

import 'package:bookkeeping/app/theme/category_icon_catalog.dart';
import 'package:bookkeeping/application/ledger/category_commands.dart';
import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/capture_draft.dart';
import 'package:bookkeeping/domain/capture/services/categorizer.dart';
import 'package:bookkeeping/domain/ledger/category_icon_keys.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_calculator.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_import_parser.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;
  final clock = FixedClock(DateTime(2026, 12, 24, 12));
  const codec = LedgerBackupCodec();
  const parser = LedgerImportParser();

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
  });

  Future<void> addExpense({
    required String categoryId,
    String merchant = '食堂',
    String amount = '18.00',
  }) async {
    final saved = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: amount,
        accountId: 'cash',
        categoryId: categoryId,
        merchant: merchant,
        note: '',
        occurredAt: DateTime(2026, 12, 23, 9),
      ),
    );
    expect(saved.isSuccess, isTrue, reason: saved.isFailure ? saved.failure.message : '');
  }

  Future<List<int>> exportRepo() async {
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
    ).call();
    return exported.requireValue;
  }

  List<int> resign(Map<String, Object?> json) {
    final payload = Map<String, Object?>.from(json)..remove('checksum');
    final checksum = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    return utf8.encode(jsonEncode({...payload, 'checksum': checksum}));
  }

  Map<String, Object?> decodeMap(List<int> bytes) {
    return Map<String, Object?>.from(jsonDecode(utf8.decode(bytes)) as Map);
  }

  test('icon catalog covers every persisted key and picker group', () {
    expect(categoryIconByKey.keys.toSet(), knownCategoryIconKeys);
    for (final group in categoryIconGroups) {
      expect(group.keys, isNotEmpty);
      for (final key in group.keys) {
        expect(categoryIconByKey.containsKey(key), isTrue, reason: key);
      }
    }
    final pickerKeys = {
      for (final group in categoryIconGroupsForPicker())
        for (final icon in group.icons) icon.key,
    };
    expect(pickerKeys, knownCategoryIconKeys);
    for (final id in ['food', 'transport', 'daily', 'shopping', 'housing', 'medical', 'fun', 'other', 'salary', 'income_other']) {
      expect(isKnownCategoryIcon(defaultIconKeyForCategory(id)), isTrue);
    }
  });

  test('rejects blank, oversized, duplicate and unknown icon names', () async {
    final save = SaveCategory(repo);
    expect((await save.call(name: '   ', type: TransactionType.expense)).failure.message, '请填写分类名称');
    expect((await save.call(name: '一二三四五六七八九', type: TransactionType.expense)).failure.message, '分类名称最多 8 个字');
    expect((await save.call(name: '旅行', type: TransactionType.transfer)).failure.message, '分类只能是支出或收入');
    expect((await save.call(name: '旅行', type: TransactionType.expense, iconKey: 'not-an-icon')).failure.message, '请选择分类图标');
    expect((await save.call(id: 'missing', name: '旅行', type: TransactionType.expense)).failure.message, '分类不存在');

    final created = await save.call(name: '  宠物  ', type: TransactionType.expense, iconKey: 'pets');
    expect(created.requireValue.name, '宠物');
    expect(created.requireValue.iconKey, 'pets');
    expect((await save.call(name: '宠物', type: TransactionType.expense)).failure.message, '已有同名分类');
    expect((await save.call(name: '餐饮', type: TransactionType.expense)).failure.message, '已有同名分类');
    expect((await save.call(name: '宠物', type: TransactionType.income, iconKey: 'wallet')).isSuccess, isTrue);
  });

  test('renaming keeps type and icon unless a new icon is chosen', () async {
    final save = SaveCategory(repo);
    final renamed = await save.call(id: 'food', name: '吃饭', type: TransactionType.income);
    expect(renamed.requireValue.type, TransactionType.expense);
    expect(renamed.requireValue.iconKey, 'restaurant');
    expect(renamed.requireValue.sortOrder, 1);

    final recolored = await save.call(id: 'food', name: '吃饭', type: TransactionType.expense, iconKey: 'noodles');
    expect(recolored.requireValue.iconKey, 'noodles');
    expect((await save.call(id: 'food', name: '交通', type: TransactionType.expense)).failure.message, '已有同名分类');
  });

  test('new categories default to the first picker icon', () async {
    final expense = await SaveCategory(repo).call(name: '宠物', type: TransactionType.expense);
    expect(expense.requireValue.iconKey, firstCategoryIconKey());
    expect(expense.requireValue.iconKey, 'game');
    final income = await SaveCategory(repo).call(name: '兼职', type: TransactionType.income);
    expect(income.requireValue.iconKey, firstCategoryIconKey());
  });

  test('delete reassigns bills, drafts and merchant memory', () async {
    await addExpense(categoryId: 'food', merchant: '食堂');
    await repo.saveDraft(
      CaptureDraft(
        id: 'draft-food',
        type: TransactionType.expense,
        amount: const Money.fromFen(1200),
        occurredAt: DateTime(2026, 12, 23, 8),
        accountId: 'wechat',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        source: EntrySource.screenshot,
        fingerprint: 'draft-food',
        rawText: '支付成功',
        reason: '待确认',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 23, 8, 1),
      ),
    );
    await repo.rememberCategory('食堂', 'food');
    expect(await repo.countCategoryUsage('food'), 2);

    expect((await DeleteCategory(repo).call('missing')).failure.message, '分类不存在');
    expect((await DeleteCategory(repo).call('food')).isSuccess, isTrue);
    expect((await repo.listTransactions()).single.categoryId, 'other');
    expect((await repo.listDrafts()).single.categoryId, 'other');
    expect(await repo.findRememberedCategory('食堂'), 'other');
  });

  test('deleting 其他 reassigns to another remaining expense category', () async {
    await addExpense(categoryId: 'other', merchant: '杂费');
    expect((await DeleteCategory(repo).call('other')).isSuccess, isTrue);
    final remaining = (await repo.listCategories()).where((item) => item.type == TransactionType.expense).toList();
    expect(remaining.any((item) => item.id == 'other'), isFalse);
    final moved = (await repo.listTransactions()).single.categoryId;
    expect(remaining.any((item) => item.id == moved), isTrue);
  });

  test('cannot delete the last expense or income category', () async {
    for (final id in ['food', 'transport', 'daily', 'shopping', 'housing', 'medical', 'fun']) {
      expect((await DeleteCategory(repo).call(id)).isSuccess, isTrue);
    }
    expect((await DeleteCategory(repo).call('other')).failure.message, '至少保留一个支出分类');
    expect((await DeleteCategory(repo).call('salary')).isSuccess, isTrue);
    expect((await DeleteCategory(repo).call('income_other')).failure.message, '至少保留一个收入分类');
  });

  test('reorder rejects incomplete lists and keeps icons', () async {
    final reorder = ReorderCategories(repo);
    expect(
      (await reorder.call(type: TransactionType.expense, orderedIds: ['food'])).failure.message,
      '分类排序无效',
    );
    expect(
      (await reorder.call(
        type: TransactionType.expense,
        orderedIds: ['food', 'food', 'daily', 'shopping', 'housing', 'medical', 'fun', 'other'],
      )).failure.message,
      '分类排序无效',
    );
    expect(
      (await reorder.call(type: TransactionType.transfer, orderedIds: ['food'])).failure.message,
      '分类只能是支出或收入',
    );

    final result = await reorder.call(
      type: TransactionType.expense,
      orderedIds: ['other', 'fun', 'medical', 'housing', 'shopping', 'daily', 'transport', 'food'],
    );
    expect(result.isSuccess, isTrue);
    final expenses = (await repo.listCategories()).where((item) => item.type == TransactionType.expense).toList();
    expect(expenses.map((item) => item.id).toList(), ['other', 'fun', 'medical', 'housing', 'shopping', 'daily', 'transport', 'food']);
    expect(expenses.first.iconKey, 'receipt');
    expect(expenses.last.iconKey, 'restaurant');
    final income = (await repo.listCategories()).where((item) => item.type == TransactionType.income).toList();
    expect(income.map((item) => item.id).toList(), ['salary', 'income_other']);
  });

  test('manual entry rejects deleted or mismatched categories', () async {
    await DeleteCategory(repo).call('food');
    final missing = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '8',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 23),
      ),
    );
    expect(missing.failure.message, '请选择分类');

    final mismatched = await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '8',
        accountId: 'cash',
        categoryId: 'salary',
        merchant: '食堂',
        note: '',
        occurredAt: DateTime(2026, 12, 23),
      ),
    );
    expect(mismatched.failure.message, '分类和收支类型不一致');
  });

  test('renamed category still shows up in monthly summary', () async {
    await addExpense(categoryId: 'food');
    await SaveCategory(repo).call(id: 'food', name: '吃饭', type: TransactionType.expense);
    final summary = const LedgerCalculator().summarize(
      transactions: await repo.listTransactions(),
      categories: await repo.listCategories(),
      now: DateTime(2026, 12, 24),
    );
    expect(summary.monthCategorySpend.single.categoryName, '吃饭');
    expect(summary.monthExpense.fen, 1800);
  });

  test('import matches custom and renamed names, and falls back after delete', () async {
    await SaveCategory(repo).call(name: '宠物', type: TransactionType.expense, iconKey: 'pets');
    await SaveCategory(repo).call(id: 'food', name: '吃饭', type: TransactionType.expense);
    final categories = await repo.listCategories();
    final accounts = await repo.listAccounts();

    ImportPreview parse(List<List<String>> rows) {
      return parser
          .parse(
            fileName: '账单.csv',
            table: SpreadsheetTable(rows),
            accounts: accounts,
            categories: categories,
            now: clock.now(),
          )
          .requireValue;
    }

    final custom = parse([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '宠物', '微信', '宠物店'],
    ]);
    expect(custom.rows.single.entry!.categoryId, categories.firstWhere((item) => item.name == '宠物').id);

    final renamed = parse([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '吃饭', '微信', '面馆'],
    ]);
    expect(renamed.rows.single.entry!.categoryId, 'food');

    final stale = parse([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);
    expect(stale.rows.single.entry!.categoryId, 'food');

    await DeleteCategory(repo).call('food');
    final afterDelete = parser
        .parse(
          fileName: '账单.csv',
          table: const SpreadsheetTable([
            ['日期', '类型', '金额', '分类', '支付方式', '商户'],
            ['2026-12-21', '支出', '16.00', '吃饭', '微信', '面馆'],
            ['2026-12-21', '支出', '9.00', '', '微信', '便利店'],
          ]),
          accounts: await repo.listAccounts(),
          categories: await repo.listCategories(),
          now: clock.now(),
        )
        .requireValue;
    expect(afterDelete.rows[0].entry!.createCategoryName, '吃饭');
    expect(afterDelete.rows[0].message, '将新增分类「吃饭」');
    expect(afterDelete.rows[1].entry!.categoryId, 'other');
    expect(afterDelete.rows[1].entry!.createCategoryName, isNull);
  });

  test('official WeChat category still maps after renaming the built-in category', () async {
    await SaveCategory(repo).call(id: 'food', name: '吃饭', type: TransactionType.expense);
    final preview = parser.parse(
      fileName: 'wechat.csv',
      table: const SpreadsheetTable([
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 12:30:00', '餐饮美食', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功'],
      ]),
      accounts: await repo.listAccounts(),
      categories: await repo.listCategories(),
      now: clock.now(),
    );
    expect(preview.requireValue.rows.single.entry!.categoryId, 'food');
  });

  test('import still works after deleting 其他 and 其他收入', () async {
    await DeleteCategory(repo).call('other');
    await DeleteCategory(repo).call('income_other');
    final preview = await PreviewLedgerImport(repo, clock).call(
      fileName: '账单.csv',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '支付方式', '商户'],
        ['2026-12-21', '支出', '16.00', '', '微信', '便利店'],
        ['2026-12-21', '收入', '20.00', '', '现金', '红包'],
        ['2026-12-21', '支出', '9.00', '不存在分类', '微信', '未知店'],
      ]),
    );
    expect(preview.requireValue.readyCount, 3);
    final committed = await CommitLedgerImport(repo, clock).call(preview.requireValue);
    expect(committed.requireValue.imported, 3);
    final categories = await repo.listCategories();
    expect(categories.any((item) => item.name == '不存在分类' && item.type == TransactionType.expense), isTrue);
    final ids = categories.map((item) => item.id).toSet();
    for (final tx in await repo.listTransactions()) {
      expect(ids.contains(tx.categoryId), isTrue);
    }
    expect(
      (await repo.listTransactions()).firstWhere((item) => item.merchant == '未知店').categoryId,
      categories.firstWhere((item) => item.name == '不存在分类').id,
    );
  });

  test('screenshot categorizer follows renamed, custom and deleted categories', () async {
    final categorizer = Categorizer(repo);
    await SaveCategory(repo).call(id: 'food', name: '吃饭', type: TransactionType.expense);
    await SaveCategory(repo).call(name: '宠物', type: TransactionType.expense, iconKey: 'pets');
    var categories = await repo.listCategories();
    expect(
      await categorizer.resolve(merchant: '瑞幸咖啡', type: TransactionType.expense, categories: categories),
      'food',
    );
    expect(
      await categorizer.resolve(
        merchant: '宠物店',
        type: TransactionType.expense,
        categories: categories,
        categoryHint: '宠物',
      ),
      categories.firstWhere((item) => item.name == '宠物').id,
    );

    await DeleteCategory(repo).call('food');
    categories = await repo.listCategories();
    expect(
      await categorizer.resolve(merchant: '瑞幸咖啡', type: TransactionType.expense, categories: categories),
      'other',
    );
  });

  test('backup keeps custom icons and restores them onto another ledger', () async {
    final created = await SaveCategory(repo).call(name: '旅行', type: TransactionType.expense, iconKey: 'flight');
    await addExpense(categoryId: created.requireValue.id, merchant: '酒店');
    final bytes = await exportRepo();
    final decoded = codec.decode(bytes);
    expect(decoded.isSuccess, isTrue, reason: decoded.isFailure ? decoded.failure.message : '');
    expect(decoded.requireValue.categories.firstWhere((item) => item.name == '旅行').iconKey, 'flight');
    expect(decoded.requireValue.categories.firstWhere((item) => item.id == 'food').iconKey, 'restaurant');

    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    final restored = await RestoreLedgerBackup(
      repository: target,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
    ).call(decoded.requireValue);
    expect(restored.isSuccess, isTrue);
    expect((await target.listCategories()).firstWhere((item) => item.name == '旅行').iconKey, 'flight');
    expect((await target.listTransactions()).single.categoryId, created.requireValue.id);
  });

  test('old backups without iconKey still restore', () async {
    final json = decodeMap(await exportRepo());
    final categories = [
      for (final item in json['categories']! as List)
        Map<String, Object?>.from(item as Map)..remove('iconKey'),
    ];
    json['categories'] = categories;
    final decoded = codec.decode(resign(json));
    expect(decoded.isSuccess, isTrue, reason: decoded.isFailure ? decoded.failure.message : '');
    expect(decoded.requireValue.categories.firstWhere((item) => item.id == 'food').iconKey, 'restaurant');
    expect(decoded.requireValue.categories.firstWhere((item) => item.id == 'salary').iconKey, 'salary');
  });

  test('backup sanitizes unknown icons and rejects broken category lists', () async {
    final json = decodeMap(await exportRepo());
    final categories = [
      for (final item in json['categories']! as List) Map<String, Object?>.from(item as Map),
    ];
    categories.first['iconKey'] = 'legacy-icon';
    json['categories'] = categories;
    final unknown = codec.decode(resign(json));
    expect(unknown.isSuccess, isTrue, reason: unknown.isFailure ? unknown.failure.message : '');
    expect(unknown.requireValue.categories.first.iconKey, 'restaurant');

    final missingIncome = decodeMap(await exportRepo());
    missingIncome['categories'] = [
      for (final item in missingIncome['categories']! as List)
        if ((item as Map)['type'] == 'expense') item,
    ];
    missingIncome['transactions'] = [];
    missingIncome['drafts'] = [];
    missingIncome['merchantMemory'] = {};
    expect(codec.decode(resign(missingIncome)).isFailure, isTrue);

    final duplicated = decodeMap(await exportRepo());
    final dupCategories = [
      for (final item in duplicated['categories']! as List) Map<String, Object?>.from(item as Map),
    ];
    dupCategories.add({
      'id': 'custom_dup',
      'name': '餐饮',
      'type': 'expense',
      'sortOrder': 99,
      'iconKey': 'pets',
    });
    duplicated['categories'] = dupCategories;
    expect(codec.decode(resign(duplicated)).failure.message, contains('分类'));
  });

  test('import after restore still sees restored custom categories', () async {
    await SaveCategory(repo).call(name: '宠物', type: TransactionType.expense, iconKey: 'pets');
    final decoded = codec.decode(await exportRepo()).requireValue;
    final target = InMemoryLedgerRepository();
    await target.ensureSeeded();
    await RestoreLedgerBackup(
      repository: target,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
    ).call(decoded);

    final preview = await PreviewLedgerImport(target, clock).call(
      fileName: '账单.csv',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '支付方式', '商户'],
        ['2026-12-21', '支出', '16.00', '宠物', '微信', '宠物店'],
      ]),
    );
    expect(preview.requireValue.rows.single.entry!.categoryId, decoded.categories.firstWhere((item) => item.name == '宠物').id);
  });
}
