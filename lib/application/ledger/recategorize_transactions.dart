import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/category_assignment_policy.dart';

class RecategorizeTransactionsCommand {
  const RecategorizeTransactionsCommand({
    required this.ids,
    required this.categoryId,
    this.rememberMerchants = false,
  });

  final List<String> ids;
  final String categoryId;
  final bool rememberMerchants;
}

class RecategorizeTransactionsResult {
  const RecategorizeTransactionsResult({
    required this.updated,
    required this.skipped,
  });

  final int updated;
  final int skipped;
}

class RecategorizeTransactions {
  RecategorizeTransactions(
    this._repository,
    this._clock, {
    CategoryAssignmentPolicy? policy,
  }) : _policy = policy ?? const CategoryAssignmentPolicy();

  final LedgerRepository _repository;
  final Clock _clock;
  final CategoryAssignmentPolicy _policy;

  Future<Result<RecategorizeTransactionsResult>> call(
    RecategorizeTransactionsCommand command,
  ) async {
    if (command.ids.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '请先选择账单'));
    }
    try {
      final categories = await _repository.listCategories();
      Category? category;
      for (final item in categories) {
        if (item.id == command.categoryId) {
          category = item;
          break;
        }
      }
      if (category == null) {
        return const Failure(AppFailure(FailureCode.invalidCategory, '请选择分类'));
      }

      final selected = <LedgerTransaction>[];
      var missing = 0;
      final seen = <String>{};
      for (final id in command.ids) {
        if (!seen.add(id)) continue;
        final existing = await _repository.findTransaction(id);
        if (existing == null) {
          missing += 1;
          continue;
        }
        selected.add(existing);
      }
      if (selected.isEmpty) {
        return const Failure(AppFailure(FailureCode.notFound, '选中的账单已经不在了'));
      }

      final invalid = _policy.validate(items: selected, category: category);
      if (invalid != null) return Failure(invalid);

      final now = _clock.now();
      final updated = <LedgerTransaction>[];
      var skipped = 0;
      for (final tx in selected) {
        if (tx.categoryId == category.id) {
          skipped += 1;
          continue;
        }
        updated.add(tx.copyWith(categoryId: category.id, updatedAt: _editedAt(tx.createdAt, now)));
      }
      if (updated.isNotEmpty) {
        await _repository.saveTransactions(updated);
      }
      if (command.rememberMerchants) {
        try {
          for (final tx in updated) {
            final merchant = tx.merchant.trim();
            if (merchant.isEmpty || merchant == '未填写商户') continue;
            await _repository.rememberCategory(merchant, category.id);
          }
        } catch (error, stack) {
          await AppLog.error('ledger', '批量改分类后记住商户失败', error: error, stackTrace: stack);
        }
      }
      await AppLog.info('ledger', '批量改分类 ${updated.length} 笔');
      return Success(
        RecategorizeTransactionsResult(updated: updated.length, skipped: skipped + missing),
      );
    } catch (error, stack) {
      await AppLog.error('ledger', '批量改分类失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '改分类失败，账本未改动'));
    }
  }
}

DateTime _editedAt(DateTime createdAt, DateTime now) {
  if (now.isAfter(createdAt)) return now;
  return createdAt.add(const Duration(microseconds: 1));
}
