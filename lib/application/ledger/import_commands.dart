import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/ledger/category_icon_keys.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/import_batch.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/import/ledger_import_models.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/ledger_import_parser.dart';

class PreviewLedgerImport {
  PreviewLedgerImport(
    this._repository,
    this._clock, {
    LedgerImportParser? parser,
  }) : _parser = parser ?? const LedgerImportParser();

  final LedgerRepository _repository;
  final Clock _clock;
  final LedgerImportParser _parser;

  Future<Result<ImportPreview>> call({
    required String fileName,
    required SpreadsheetTable table,
  }) async {
    await _repository.ensureSeeded();
    final preview = _parser.parse(
      fileName: fileName,
      table: table,
      accounts: await _repository.listAccounts(),
      categories: await _repository.listCategories(),
      now: _clock.now(),
    );
    if (preview is Failure<ImportPreview>) {
      await AppLog.warn('import', preview.failure.message);
      return preview;
    }

    final rows = <ImportPreviewRow>[];
    final remaining = <String, int>{};
    for (final row in preview.requireValue.rows) {
      final entry = row.entry;
      if (row.status != ImportRowStatus.ready || entry == null) {
        rows.add(row);
        continue;
      }
      remaining[entry.fingerprint] ??= (await _repository.findByFingerprint(entry.fingerprint)).length;
      if (remaining[entry.fingerprint]! > 0) {
        remaining[entry.fingerprint] = remaining[entry.fingerprint]! - 1;
        rows.add(
          ImportPreviewRow(
            lineNumber: row.lineNumber,
            status: ImportRowStatus.skipped,
            message: '账本里已有同一笔，已跳过',
            merchant: row.merchant,
            amountText: row.amountText,
            typeLabel: row.typeLabel,
          ),
        );
      } else {
        rows.add(row);
      }
    }

    final next = ImportPreview(
      fileName: preview.requireValue.fileName,
      sourceLabel: preview.requireValue.sourceLabel,
      rows: rows,
      notice: preview.requireValue.notice,
    );
    await AppLog.info('import', '预览 ${next.fileName}，可导入 ${next.readyCount} 笔');
    return Success(next);
  }
}

class CommitLedgerImport {
  CommitLedgerImport(this._repository, this._clock, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final Clock _clock;
  final Uuid _uuid;

  Future<Result<ImportCommitResult>> call(ImportPreview preview) async {
    try {
      return await _commit(preview);
    } catch (error, stack) {
      await AppLog.error('import', '导入失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.importFailed, '导入失败，账本未改动'));
    }
  }

  Future<Result<ImportCommitResult>> _commit(ImportPreview preview) async {
    final ready = preview.rows.where((row) => row.status == ImportRowStatus.ready && row.entry != null);
    if (ready.isEmpty) {
      return const Failure(AppFailure(FailureCode.importFailed, '没有可导入的账单'));
    }

    var imported = 0;
    var skipped = preview.skippedCount;
    final now = _clock.now();
    final pending = <LedgerTransaction>[];
    final importedEntries = <({ParsedImportEntry entry, String categoryId})>[];
    final remaining = <String, int>{};
    final createdCategories = <String, Category>{};
    final newCategories = <Category>[];
    final batchId = _uuid.v4();
    for (final row in ready) {
      final entry = row.entry!;
      remaining[entry.fingerprint] ??= (await _repository.findByFingerprint(entry.fingerprint)).length;
      if (remaining[entry.fingerprint]! > 0) {
        remaining[entry.fingerprint] = remaining[entry.fingerprint]! - 1;
        skipped += 1;
        continue;
      }
      final categoryId = await _ensureCategory(entry, createdCategories, newCategories);
      importedEntries.add((entry: entry, categoryId: categoryId));
      pending.add(
        LedgerTransaction(
          id: _uuid.v4(),
          type: entry.type,
          amount: entry.amount,
          occurredAt: entry.occurredAt,
          accountId: entry.accountId,
          counterAccountId: entry.counterAccountId,
          categoryId: categoryId,
          merchant: entry.merchant,
          note: entry.note,
          source: EntrySource.importFile,
          fingerprint: entry.fingerprint,
          createdAt: now,
          updatedAt: now,
          importBatchId: batchId,
        ),
      );
      imported += 1;
    }
    if (pending.isNotEmpty) {
      await _repository.commitImportedBatch(
        batch: ImportBatch(
          id: batchId,
          sourceLabel: preview.sourceLabel,
          fileName: preview.fileName,
          importedCount: imported,
          skippedCount: skipped,
          createdAt: now,
        ),
        transactions: pending,
        createdCategories: newCategories,
      );
    }
    try {
      for (final item in importedEntries) {
        if (item.entry.categoryExplicit && item.entry.merchant != '未填写商户') {
          await _repository.rememberCategory(item.entry.merchant, item.categoryId);
        }
      }
    } catch (error, stack) {
      await AppLog.error('import', '导入后记住商户失败', error: error, stackTrace: stack);
    }

    await AppLog.info('import', '导入完成 $imported 笔，跳过 $skipped 笔');
    return Success(ImportCommitResult(
      imported: imported,
      skipped: skipped,
      batchId: pending.isEmpty ? null : batchId,
    ));
  }

  Future<String> _ensureCategory(
    ParsedImportEntry entry,
    Map<String, Category> createdCategories,
    List<Category> newCategories,
  ) async {
    final createName = entry.createCategoryName?.trim() ?? '';
    if (createName.isEmpty) return entry.categoryId;
    if (createName.length > 8) return entry.categoryId;

    final type = entry.type == TransactionType.income ? TransactionType.income : TransactionType.expense;
    final cacheKey = '${type.name}|$createName';
    final cached = createdCategories[cacheKey];
    if (cached != null) return cached.id;

    final categories = [
      ...await _repository.listCategories(),
      ...newCategories,
    ];
    for (final category in categories) {
      if (category.type == type && category.name == createName) {
        createdCategories[cacheKey] = category;
        return category.id;
      }
    }

    final income = type == TransactionType.income;
    final sortOrder = categories.isEmpty
        ? 1
        : categories.map((item) => item.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final created = Category(
      id: 'custom_${_uuid.v4()}',
      name: createName,
      type: type,
      sortOrder: sortOrder,
      iconKey: resolveCategoryIconKey(createName) ?? defaultIconKeyForCategory(null, income: income),
    );
    newCategories.add(created);
    createdCategories[cacheKey] = created;
    await AppLog.info('import', '导入时新增分类 $createName');
    return created.id;
  }
}
